/// Turning a formula's text into an AST: the tokeniser and the parser.
///
/// Mirrors Grimoire's `expressions/parser.py`. A formula is parsed, never
/// executed: only the evaluator walks these nodes.
library;

import 'values.dart';

/// How deeply parentheses, calls, conditionals and unary operators may nest.
const maxExpressionDepth = 64;

/// The longest expression parsed, in characters.
const maxExpressionLength = 20000;

/// Functions a formula may call, besides the per-row forms. Kept beside the
/// parser so an unknown name is refused at parse time, as on the server.
const knownFunctions = {
  'floor', 'ceil', 'round', 'abs', 'min', 'max', 'sum', 'len', 'if', 'clamp', 'signed', //
  'concat', 'count_where', 'sum_where', 'any_where', 'column', 'contains', 'ref', 'sum_refs',
  'has_ref', 'count_refs', 'sum_qty', 'at',
};

/// Forms whose arguments are evaluated once per row of a list.
const eachForms = {'sum_each', 'max_each', 'min_each', 'count_each'};

sealed class Node {
  const Node();
}

class ConstNode extends Node {
  const ConstNode(this.value);
  final Object? value;
}

class NameNode extends Node {
  const NameNode(this.path);
  final List<String> path;
}

class NegNode extends Node {
  const NegNode(this.operand);
  final Node operand;
}

class NotNode extends Node {
  const NotNode(this.operand);
  final Node operand;
}

class AndNode extends Node {
  const AndNode(this.left, this.right);
  final Node left;
  final Node right;
}

class OrNode extends Node {
  const OrNode(this.left, this.right);
  final Node left;
  final Node right;
}

class CondNode extends Node {
  const CondNode(this.condition, this.whenTrue, this.whenFalse);
  final Node condition;
  final Node whenTrue;
  final Node whenFalse;
}

class CompareNode extends Node {
  const CompareNode(this.op, this.left, this.right);
  final String op;
  final Node left;
  final Node right;
}

class BinaryNode extends Node {
  const BinaryNode(this.op, this.left, this.right);
  final String op;
  final Node left;
  final Node right;
}

class CallNode extends Node {
  const CallNode(this.name, this.args);
  final String name;
  final List<Node> args;
}

/// How many nodes [node] holds: what one row of it costs in a per-row form.
int nodeSize(Node node) => switch (node) {
  ConstNode() || NameNode() => 1,
  NegNode(:final operand) || NotNode(:final operand) => 1 + nodeSize(operand),
  AndNode(:final left, :final right) ||
  OrNode(:final left, :final right) ||
  CompareNode(:final left, :final right) ||
  BinaryNode(:final left, :final right) => 1 + nodeSize(left) + nodeSize(right),
  CondNode(:final condition, :final whenTrue, :final whenFalse) =>
    1 + nodeSize(condition) + nodeSize(whenTrue) + nodeSize(whenFalse),
  CallNode(:final args) => 1 + args.fold(0, (n, a) => n + nodeSize(a)),
};

enum _Kind { number, string, literal, name, op, end }

class _Token {
  const _Token(this.kind, this.value);
  final _Kind kind;
  final Object? value;
}

final _tokenRe = RegExp(
  r'''(\s+)|([0-9]+\.[0-9]+|[0-9]+)|('[^']*'|"[^"]*")|([A-Za-z_][A-Za-z0-9_]*)|(<=|>=|==|!=|&&|\|\||[-+*/%<>(),?:.])''',
);

const _wordOps = {'and': '&&', 'or': '||', 'not': 'not'};
const _keywords = {'true': true, 'false': false, 'null': null};
const _comparisons = {'==', '!=', '<', '<=', '>', '>='};

List<_Token> _tokenise(String source) {
  final tokens = <_Token>[];
  var pos = 0;
  while (pos < source.length) {
    final m = _tokenRe.matchAsPrefix(source, pos);
    if (m == null) throw ExpressionError('Unexpected character ${source[pos]} at $pos');
    pos = m.end;
    final text = m.group(0)!;
    if (m.group(1) != null) continue;
    if (m.group(2) != null) {
      if (text.length > maxNumberLength) throw ExpressionError('Number at ${m.start} is too long');
      tokens.add(_Token(_Kind.number, text.contains('.') ? double.parse(text) : int.parse(text)));
    } else if (m.group(3) != null) {
      tokens.add(_Token(_Kind.string, text.substring(1, text.length - 1)));
    } else if (m.group(4) != null) {
      final lowered = text.toLowerCase();
      if (_wordOps.containsKey(lowered)) {
        tokens.add(_Token(_Kind.op, _wordOps[lowered]));
      } else if (_keywords.containsKey(lowered)) {
        tokens.add(_Token(_Kind.literal, _keywords[lowered]));
      } else {
        tokens.add(_Token(_Kind.name, text));
      }
    } else {
      tokens.add(_Token(_Kind.op, text));
    }
  }
  tokens.add(const _Token(_Kind.end, null));
  return tokens;
}

class _Parser {
  _Parser(this.tokens);

  final List<_Token> tokens;
  var pos = 0;
  var depth = 0;

  void descend() {
    if (++depth > maxExpressionDepth) {
      throw const ExpressionError('Expression is nested too deeply');
    }
  }

  _Token get peek => tokens[pos];

  _Token take() => tokens[pos++];

  bool atOp(Set<String> ops) => peek.kind == _Kind.op && ops.contains(peek.value);

  void expectOp(String op) {
    final t = take();
    if (t.kind != _Kind.op || t.value != op) throw ExpressionError("Expected '$op'");
  }

  Node expression() {
    descend();
    try {
      final condition = or();
      if (atOp(const {'?'})) {
        take();
        final whenTrue = expression();
        expectOp(':');
        return CondNode(condition, whenTrue, expression());
      }
      return condition;
    } finally {
      depth--;
    }
  }

  Node or() {
    var node = and();
    while (atOp(const {'||'})) {
      take();
      node = OrNode(node, and());
    }
    return node;
  }

  Node and() {
    var node = not();
    while (atOp(const {'&&'})) {
      take();
      node = AndNode(node, not());
    }
    return node;
  }

  Node not() {
    if (atOp(const {'not'})) {
      take();
      descend();
      try {
        return NotNode(not());
      } finally {
        depth--;
      }
    }
    return comparison();
  }

  Node comparison() {
    var node = additive();
    while (atOp(_comparisons)) {
      final op = take().value! as String;
      node = CompareNode(op, node, additive());
    }
    return node;
  }

  Node additive() {
    var node = multiplicative();
    while (atOp(const {'+', '-'})) {
      final op = take().value! as String;
      node = BinaryNode(op, node, multiplicative());
    }
    return node;
  }

  Node multiplicative() {
    var node = unary();
    while (atOp(const {'*', '/', '%'})) {
      final op = take().value! as String;
      node = BinaryNode(op, node, unary());
    }
    return node;
  }

  Node unary() {
    if (atOp(const {'-', '+'})) {
      final op = take().value;
      descend();
      final Node operand;
      try {
        operand = unary();
      } finally {
        depth--;
      }
      return op == '-' ? NegNode(operand) : operand;
    }
    return primary();
  }

  Node primary() {
    final t = take();
    switch (t.kind) {
      case _Kind.number || _Kind.string || _Kind.literal:
        return ConstNode(t.value);
      case _Kind.op when t.value == '(':
        final node = expression();
        expectOp(')');
        return node;
      case _Kind.name:
        final name = t.value! as String;
        if (atOp(const {'('})) {
          take();
          final args = <Node>[];
          if (!atOp(const {')'})) {
            args.add(expression());
            while (atOp(const {','})) {
              take();
              args.add(expression());
            }
          }
          expectOp(')');
          final lowered = name.toLowerCase();
          if (!knownFunctions.contains(lowered) && !eachForms.contains(lowered)) {
            throw ExpressionError('Unknown function $name');
          }
          return CallNode(lowered, args);
        }
        final path = [name];
        while (atOp(const {'.'})) {
          take();
          final next = take();
          if (next.kind != _Kind.name) throw const ExpressionError("Expected a name after '.'");
          path.add(next.value! as String);
        }
        return NameNode(path);
      default:
        throw ExpressionError('Unexpected ${t.value} in expression');
    }
  }
}

/// Parses an expression, throwing [ExpressionError] if it is not valid.
Node parse(String source) {
  if (source.trim().isEmpty) throw const ExpressionError('Expression is empty');
  if (source.length > maxExpressionLength) throw const ExpressionError('Expression is too long');
  final parser = _Parser(_tokenise(source));
  final node = parser.expression();
  if (parser.peek.kind != _Kind.end) {
    throw ExpressionError('Unexpected trailing ${parser.peek.value}');
  }
  return node;
}
