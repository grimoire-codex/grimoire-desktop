import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grimoire_client/grimoire_client.dart';

import '../app/theme.dart';

/// Shows [value]'s data, a spinner while it loads, or a readable error with Retry.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.value, required this.data, this.onRetry});

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    // A refresh keeps showing what was there until the new data arrives.
    if (value.hasValue) return data(value.requireValue);
    if (value.hasError) return ErrorMessage(error: value.error!, onRetry: onRetry);
    return const Center(child: CircularProgressIndicator());
  }
}

/// A plain-language message for a failed request.
String describeError(Object error) {
  if (error is GrimoireException) {
    if (error.isUnauthorized) return 'Your sign-in has expired. Sign in again to continue.';
    if (error.isForbidden) return "You don't have access to this.";
    if (error.isNotFound) return 'This is no longer in the library.';
    return error.message;
  }
  return 'Something went wrong: $error';
}

class ErrorMessage extends StatelessWidget {
  const ErrorMessage({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final offline = error is GrimoireException && (error as GrimoireException).isNetwork;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.cloud_off_outlined : Icons.error_outline,
              size: 36,
              color: GrimoireColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(describeError(error), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }
}
