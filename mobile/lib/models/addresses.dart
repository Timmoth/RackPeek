import 'inventory.dart';

const _httpsPorts = {443, 8006, 8443, 9443};
const _httpPorts = {
  80,
  631,
  3000,
  5000,
  7860,
  8000,
  8080,
  8096,
  8123,
  9000,
  9090,
  11434,
  32400, //
};
final _host = RegExp(r'^[A-Za-z0-9.-]+$');

/// A link a browser can open, or null. Follows the server's `ServiceEndpoint`:
/// without a URL, only ports that usually serve web pages get a link.
String? browsableUrl(Network? network, {String? fallbackIp}) {
  if (network == null) return null;
  final url = network.url;
  if (url != null && url.trim().isNotEmpty) return isWebUrl(url) ? url : null;

  final ip = _present(network.ip) ?? _present(fallbackIp);
  final port = network.port;
  if (ip == null || port == null || !_host.hasMatch(ip)) return null;
  final stated = network.protocol?.trim().toLowerCase();
  final scheme = stated == 'http' || stated == 'https'
      ? stated
      : _httpsPorts.contains(port)
      ? 'https'
      : _httpPorts.contains(port)
      ? 'http'
      : null;
  if (scheme == null) return null;
  return Uri(scheme: scheme, host: ip, port: port, path: '/').toString();
}

bool isWebUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null &&
      uri.host.isNotEmpty &&
      (uri.isScheme('http') || uri.isScheme('https'));
}

/// The address of a system or service: its own, or that of the only system it
/// runs on.
String? effectiveIp(InventoryDocument document, Resource resource) {
  final seen = <String>{};
  Resource? current = resource;
  while (current != null && seen.add(current.name.toLowerCase())) {
    final own = _present(
      current.kind == 'Service' ? current.network?.ip : current.ip,
    );
    if (own != null) return own;
    if (current.runsOn.length != 1) return null;
    final parent = document.byName(current.runsOn.single);
    current = parent?.kind == 'System' ? parent : null;
  }
  return null;
}

/// One line of the addresses shown for a resource.
class Address {
  const Address(this.text, {this.detail, this.url});

  final String text;
  final String? detail;
  final String? url;
}

List<Address> addressesOf(InventoryDocument document, Resource resource) {
  final ip = effectiveIp(document, resource);
  if (resource.kind == 'System') {
    return [if (_present(resource.ip) != null) Address(ip!)];
  }
  final network = resource.network;
  final result = <Address>[];
  void add(Address address) {
    if (address.text.isNotEmpty &&
        !result.any(
          (other) =>
              other.text == address.text &&
              (address.detail == null || other.detail == address.detail),
        )) {
      result.add(address);
    }
  }

  String join(String? ip, int? port) =>
      ip == null ? '' : (port == null ? ip : '$ip:$port');

  if (network != null) {
    final url = _present(network.url);
    if (url != null) add(Address(url, url: browsableUrl(network)));
    add(
      Address(
        join(ip, network.port),
        detail: _present(network.protocol),
        url: browsableUrl(
          Network(
            ip: network.ip,
            port: network.port,
            protocol: network.protocol,
          ),
          fallbackIp: ip,
        ),
      ),
    );
  }
  for (final endpoint in resource.endpoints) {
    final url = _present(endpoint.url);
    add(
      Address(
        url ?? join(_present(endpoint.ip), endpoint.port),
        detail: _present(endpoint.protocol),
        url: browsableUrl(endpoint),
      ),
    );
  }
  return result;
}

/// The recorded addresses in one /24 network. [prefix] is its first three
/// numbers, or null for addresses that are not IPv4.
class Subnet {
  Subnet._(this.prefix, this.addresses, this.nextFree);

  final String? prefix;
  final Map<String, List<Resource>> addresses;
  final String? nextFree;

  String get name => prefix == null ? 'Other addresses' : '$prefix.0/24';
}

/// Every recorded address, grouped by network and narrowed to [filter]: part of
/// an address, name or port, or `:` and the start of a port.
List<Subnet> subnetsOf(InventoryDocument document, {String filter = ''}) {
  final byPrefix = <String?, Map<String, List<Resource>>>{};
  for (final resource in document.resources) {
    if (resource.kind != 'System' && resource.kind != 'Service') continue;
    final ips = {
      ?effectiveIp(document, resource),
      for (final endpoint in resource.endpoints) ?_present(endpoint.ip),
    };
    for (final ip in ips) {
      final parts = _octets(ip);
      byPrefix
          .putIfAbsent(parts?.take(3).join('.'), () => {})
          .putIfAbsent(parts?.join('.') ?? ip, () => [])
          .add(resource);
    }
  }

  final query = filter.trim().toLowerCase();
  bool matches(String ip, Resource resource) {
    if (query.isEmpty) return true;
    final ports = [
      ?resource.network?.port,
      for (final endpoint in resource.endpoints) ?endpoint.port,
    ].map((port) => '$port');
    if (query.startsWith(':')) {
      return ports.any((port) => port.startsWith(query.substring(1).trim()));
    }
    return ip.contains(query) ||
        resource.name.toLowerCase().contains(query) ||
        ports.any((port) => port.contains(query));
  }

  final prefixes = byPrefix.keys.toList()..sort(_compareAddresses);
  final result = <Subnet>[];
  for (final prefix in prefixes) {
    final all = byPrefix[prefix]!;
    final shown = <String, List<Resource>>{};
    for (final ip in all.keys.toList()..sort(_compareAddresses)) {
      final resources = all[ip]!.where((r) => matches(ip, r)).toList();
      if (resources.isNotEmpty) shown[ip] = resources;
    }
    if (shown.isEmpty) continue;
    result.add(
      Subnet._(prefix, shown, prefix == null ? null : _nextFree(prefix, all)),
    );
  }
  return result;
}

/// Starts at .2, because .1 is usually the router and routers have no address
/// field.
String? _nextFree(String prefix, Map<String, List<Resource>> used) {
  for (var host = 2; host < 255; host++) {
    if (!used.containsKey('$prefix.$host')) return '$prefix.$host';
  }
  return null;
}

List<int>? _octets(String ip) {
  final parts = ip.split('.').map(int.tryParse).toList();
  final valid =
      parts.length == 4 && parts.every((p) => p != null && p >= 0 && p <= 255);
  return valid ? parts.cast<int>() : null;
}

int _compareAddresses(String? a, String? b) {
  if (a == null || b == null) return (a == null ? 1 : 0) - (b == null ? 1 : 0);
  final left = a.split('.').map(int.tryParse).toList();
  final right = b.split('.').map(int.tryParse).toList();
  if (left.contains(null) || right.contains(null)) return a.compareTo(b);
  for (var i = 0; i < left.length && i < right.length; i++) {
    if (left[i] != right[i]) return left[i]!.compareTo(right[i]!);
  }
  return left.length.compareTo(right.length);
}

String? _present(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();
