import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/net/public_url.dart';

void main() {
  test('rejects private, reserved and loopback IPv4 ranges', () {
    for (final value in [
      '0.0.0.0', '10.0.0.1', '100.64.0.1', '127.0.0.1',
      '169.254.169.254', '172.16.0.1', '192.168.1.1', '192.0.2.1',
      '198.18.0.1', '203.0.113.1', '224.0.0.1',
    ]) {
      expect(PublicUrlGuard.isPublicAddress(InternetAddress(value)), isFalse,
          reason: value);
    }
  });

  test('accepts public IPv4 and IPv6 unicast', () {
    for (final value in ['1.1.1.1', '8.8.8.8', '203.1.2.3',
      '2606:4700:4700::1111']) {
      expect(PublicUrlGuard.isPublicAddress(InternetAddress(value)), isTrue,
          reason: value);
    }
  });

  test('rejects local and special IPv6 ranges', () {
    for (final value in ['::', '::1', 'fc00::1', 'fe80::1', 'ff02::1',
      '2001:db8::1', '2002::1']) {
      expect(PublicUrlGuard.isPublicAddress(InternetAddress(value)), isFalse,
          reason: value);
    }
  });

  test('rejects unsafe URL forms before DNS lookup', () async {
    expect(await PublicUrlGuard.allows(Uri.parse('file:///etc/passwd')), isFalse);
    expect(await PublicUrlGuard.allows(Uri.parse('http://u:p@example.com')), isFalse);
    expect(await PublicUrlGuard.allows(Uri.parse('http://127.0.0.1')), isFalse);
    expect(await PublicUrlGuard.allows(Uri.parse('http://[::1]')), isFalse);
  });

  test('allows RFC 1918 LAN addresses only when allowLan is on', () {
    final saved = PublicUrlGuard.allowLan;
    addTearDown(() => PublicUrlGuard.allowLan = saved);
    for (final value in ['10.0.0.5', '172.20.1.1', '192.168.1.10']) {
      PublicUrlGuard.allowLan = true;
      expect(PublicUrlGuard.isAllowedAddress(InternetAddress(value)), isTrue,
          reason: value);
      PublicUrlGuard.allowLan = false;
      expect(PublicUrlGuard.isAllowedAddress(InternetAddress(value)), isFalse,
          reason: value);
    }
    PublicUrlGuard.allowLan = true;
    // Never reachable, even with LAN access on.
    for (final value in ['127.0.0.1', '169.254.169.254', '0.0.0.0']) {
      expect(PublicUrlGuard.isAllowedAddress(InternetAddress(value)), isFalse,
          reason: value);
    }
  });
}
