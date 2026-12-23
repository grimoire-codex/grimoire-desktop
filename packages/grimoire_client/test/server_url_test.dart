import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

void main() {
  String norm(String input) => normalizeServerUrl(input).toString();

  test('adds https to a bare host', () {
    expect(norm('grimoire.example.com'), 'https://grimoire.example.com');
  });

  test('uses http for localhost and loopback', () {
    expect(norm('localhost:9481'), 'http://localhost:9481');
    expect(norm('127.0.0.1:9481'), 'http://127.0.0.1:9481');
    expect(norm('[::1]:9481'), 'http://[::1]:9481');
  });

  test('keeps an explicit scheme and port', () {
    expect(norm('http://nas.lan:9481'), 'http://nas.lan:9481');
  });

  test('drops trailing slashes and a pasted /api', () {
    expect(norm('https://example.org/grimoire/api/'), 'https://example.org/grimoire');
    expect(norm(' https://example.org/// '), 'https://example.org');
  });

  test('drops a query or fragment pasted with the address', () {
    expect(norm('https://example.org/library?tab=1#top'), 'https://example.org/library');
  });

  test('rejects empty input and other schemes', () {
    expect(() => normalizeServerUrl('  '), throwsFormatException);
    expect(() => normalizeServerUrl('ftp://example.org'), throwsFormatException);
    expect(() => normalizeServerUrl('https://'), throwsFormatException);
  });

  test('the home network is private addresses and names only it knows', () {
    for (final host in [
      'nas', 'nas.lan', 'NAS.local', 'grimoire.home.arpa', '10.0.0.2', '172.31.0.1', //
      '192.168.1.5:9481',
      '127.0.0.1',
      '169.254.1.1',
      '100.100.1.1',
      '[::1]',
      '[fd00::1]',
      '[fe80::1]',
    ]) {
      expect(onHomeNetwork(Uri.parse('https://$host')), isTrue, reason: host);
    }
    for (final host in [
      'grimoire.example', 'lan.example.com', '8.8.8.8', '172.32.0.1', '100.128.0.1', //
      '[2606:4700::1]',
    ]) {
      expect(onHomeNetwork(Uri.parse('https://$host')), isFalse, reason: host);
    }
  });
}
