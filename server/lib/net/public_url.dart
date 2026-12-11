import 'dart:io';

/// Guards server-side fetches that originate from a browser-supplied URL.
///
/// A hostname is safe only when every DNS answer is globally routable unicast.
/// [configurePinnedConnections] repeats that lookup at connection time and
/// connects to a validated numeric address, preventing a DNS-rebinding window
/// between validation and HttpClient's own hostname resolution.
class PublicUrlGuard {
  const PublicUrlGuard._();

  /// Whether private LAN ranges (10/8, 172.16/12, 192.168/16, fc00::/7) are
  /// reachable. NAS users run Jellyfin/Emby/Subsonic on the LAN, and their
  /// plugin cover art lives there, so this defaults to on. Loopback,
  /// link-local (cloud metadata) and other reserved ranges stay blocked.
  /// Set `YPM_BLOCK_PRIVATE_NETWORK=1` to restore the strict public-only mode.
  static bool allowLan =
      !const {'1', 'true', 'yes'}.contains(
        (Platform.environment['YPM_BLOCK_PRIVATE_NETWORK'] ?? '').toLowerCase(),
      );

  /// Set to true in test environments to allow loopback addresses.
  /// Should only be toggled in tests, never in production.
  static bool testAllowLoopback = false;

  /// Addresses of [host] that may be connected to. With [lan] false only the
  /// public internet qualifies (no private LAN ranges, even when [allowLan] is
  /// on): use that for addresses that came from the browser or from a remote
  /// service, which have no business on the local network.
  static Future<List<InternetAddress>> publicAddresses(
    String host, {
    bool lan = true,
  }) async {
    final literal = InternetAddress.tryParse(host);
    final List<InternetAddress> addresses;
    try {
      addresses = literal == null
          ? await InternetAddress.lookup(host)
          : [literal];
    } on SocketException {
      return const [];
    }
    if (addresses.isEmpty) return const [];
    // In test mode, keep loopback addresses; otherwise filter them out.
    // Never allow link-local, private, or reserved addresses even in test mode.
    if (testAllowLoopback) {
      return addresses.where((a) => a.isLoopback || isPublicAddress(a)).toList();
    }
    return addresses.where((a) => isAllowedAddress(a, lan: lan)).toList();
  }

  /// [isPublicAddress], plus private LAN addresses when [allowLan] is on and
  /// [lan] is true.
  static bool isAllowedAddress(InternetAddress address, {bool lan = true}) =>
      isPublicAddress(address) || (lan && allowLan && isLanAddress(address));

  /// Whether a finished connection's remote end is acceptable (loopback only
  /// in tests, see [testAllowLoopback]).
  static bool peerAllowed(InternetAddress address, {bool lan = true}) =>
      (testAllowLoopback && address.isLoopback) ||
      isAllowedAddress(address, lan: lan);

  /// RFC 1918 IPv4 and unique-local IPv6 (also when IPv4-mapped).
  static bool isLanAddress(InternetAddress address) {
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4 && b.length == 4) {
      return _isPrivateV4(b);
    }
    if (address.type == InternetAddressType.IPv6 && b.length == 16) {
      final mapped = b.take(10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
      if (mapped) return _isPrivateV4(b.sublist(12));
      return (b[0] & 0xfe) == 0xfc; // fc00::/7
    }
    return false;
  }

  static bool _isPrivateV4(List<int> b) =>
      b[0] == 10 ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
      (b[0] == 192 && b[1] == 168);

  static Future<bool> allows(Uri uri, {bool lan = true}) async {
    if (!isSchemeAllowed(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return false;
    }
    return (await publicAddresses(uri.host, lan: lan)).isNotEmpty;
  }

  static bool isSchemeAllowed(String scheme) =>
      scheme == 'http' || scheme == 'https';

  /// Makes all HttpClient connections direct and pins each one to a validated
  /// DNS answer. The URI hostname is retained by HttpClient for the HTTP Host
  /// header, TLS SNI and certificate validation.
  static void configurePinnedConnections(HttpClient client, {bool lan = true}) {
    client.findProxy = (_) => 'DIRECT';
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      if (proxyHost != null || proxyPort != null) {
        throw const SocketException('Image proxy connections must be direct');
      }
      final addresses = await publicAddresses(uri.host, lan: lan);
      if (addresses.isEmpty) {
        throw const SocketException('Image host resolved to a non-public address');
      }
      Object? lastError;
      for (final address in addresses) {
        try {
          // This factory replaces HttpClient's own connect step, so for https
          // it must also do the TLS handshake. A plain socket here sent every
          // https request in clear text to port 443 (Cloudflare answered
          // "400 The plain HTTP request was sent to HTTPS port"), which broke
          // every https cover and every guarded https download.
          // `address.host` is the looked-up host name, which SecureSocket uses
          // for SNI and for checking the certificate.
          if (uri.scheme == 'https') {
            // NAS servers on the LAN commonly use a self-signed certificate;
            // accept that for private addresses only (never for the internet).
            return await SecureSocket.startConnect(
              address,
              uri.port,
              onBadCertificate: (_) => lan && allowLan && isLanAddress(address),
            );
          }
          return await Socket.startConnect(address, uri.port);
        } on SocketException catch (e) {
          lastError = e;
        }
      }
      throw SocketException('Unable to connect to public image host: $lastError');
    };
  }

  /// Exposed for unit tests and for callers that already resolved DNS.
  static bool isPublicAddress(InternetAddress address) {
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      return _isPublicV4(b);
    }

    if (address.type != InternetAddressType.IPv6 || b.length != 16) {
      return false;
    }
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    if (b.every((x) => x == 0)) return false;

    // IPv4-mapped IPv6 (::ffff:a.b.c.d) must receive IPv4 checks too.
    final mapped = b.take(10).every((x) => x == 0) &&
        b[10] == 0xff &&
        b[11] == 0xff;
    if (mapped) return _isPublicV4(b.sublist(12));

    // Only global-unicast 2000::/3 is accepted.
    if ((b[0] & 0xe0) != 0x20) return false;
    // Special-purpose and documentation allocations.
    if (b[0] == 0x20 && b[1] == 0x01) {
      if (b[2] <= 0x01) return false; // 2001:0000::/23 special-purpose
      if (b[2] == 0x0d && b[3] == 0xb8) return false; // 2001:db8::/32
    }
    if (b[0] == 0x20 && b[1] == 0x02) return false; // 6to4
    if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b) {
      return false; // NAT64 well-known prefix
    }
    return true;
  }

  static bool _isPublicV4(List<int> b) {
    if (b.length != 4) return false;
    final a = b[0], second = b[1], third = b[2];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 169 && second == 254) return false; // link-local
    if (a == 172 && second >= 16 && second <= 31) return false;
    if (a == 192 && (second == 168 || second == 0 || second == 2)) {
      return false;
    }
    if (a == 100 && second >= 64 && second <= 127) return false; // CGNAT
    if (a == 198 && (second == 18 || second == 19)) return false; // benchmark
    if (a == 198 && second == 51 && third == 100) return false;
    if (a == 203 && second == 0 && third == 113) return false;
    if (a == 192 && second == 88 && third == 99) return false;
    return true;
  }
}
