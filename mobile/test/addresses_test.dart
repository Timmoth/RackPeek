import 'package:flutter_test/flutter_test.dart';
import 'package:rackpeek_mobile/models/addresses.dart';
import 'package:rackpeek_mobile/models/inventory.dart';

InventoryDocument _document(List<Map<String, dynamic>> resources) =>
    InventoryDocument.fromJson({'version': 5, 'resources': resources});

Map<String, dynamic> _system(String name, {String? ip, List<String>? on}) => {
  'kind': 'System',
  'name': name,
  'ip': ?ip,
  'runsOn': ?on,
};

Map<String, List<String>> _names(Subnet subnet) => {
  for (final entry in subnet.addresses.entries)
    entry.key: [for (final resource in entry.value) resource.name],
};

void main() {
  test('links match the ones the web app makes', () {
    String? link(int? port, {String? protocol, String? ip = '10.0.50.105'}) =>
        browsableUrl(Network(ip: ip, port: port, protocol: protocol));

    for (final port in [22, 445, 1883, 53, 3306, 9987, null]) {
      expect(link(port), isNull, reason: '$port');
    }
    expect(link(80), 'http://10.0.50.105/');
    expect(link(3000, protocol: 'TCP'), 'http://10.0.50.105:3000/');
    expect(link(443), 'https://10.0.50.105/');
    expect(link(8006), 'https://10.0.50.105:8006/');
    expect(link(9999, protocol: 'https'), 'https://10.0.50.105:9999/');
    expect(link(9999, protocol: 'HTTP'), 'http://10.0.50.105:9999/');
    for (final ip in ['host name with spaces', 'a/b', 'fe80::1', '[::1]']) {
      expect(() => link(80, ip: ip), returnsNormally, reason: ip);
    }
    for (final url in [
      'javascript:void(0)',
      'data:text/plain,x',
      'not a URL',
    ]) {
      expect(
        browsableUrl(Network(ip: '10.0.0.1', port: 80, url: url)),
        isNull,
        reason: url,
      );
    }
    expect(
      browsableUrl(Network(url: 'https://git.example.com/', port: 22)),
      'https://git.example.com/',
    );
  });

  test('a service borrows the address of what it runs on', () {
    final document = _document([
      _system('pve', ip: '10.0.0.5'),
      _system('vm', on: ['pve']),
      _system('loop1', on: ['loop2']),
      _system('loop2', on: ['loop1']),
      {
        'kind': 'Service',
        'name': 'web',
        'network': {'port': 8080},
        'runsOn': ['vm'],
      },
      {
        'kind': 'Service',
        'name': 'spread',
        'network': {'port': 8080},
        'runsOn': ['vm', 'pve'],
      },
    ]);

    final address = addressesOf(document, document.byName('web')!).single;
    expect(address.text, '10.0.0.5:8080');
    expect(address.url, 'http://10.0.0.5:8080/');
    expect(addressesOf(document, document.byName('spread')!), isEmpty);
    expect(effectiveIp(document, document.byName('loop1')!), isNull);
  });

  test('addresses are grouped by network in number order', () {
    final document = _document([
      _system('ten', ip: '10.0.10.4'),
      _system('b', ip: '10.0.2.10'),
      _system('a', ip: '10.0.2.2'),
      _system('v6', ip: 'fe80::1'),
      {
        'kind': 'Service',
        'name': 'web',
        'network': {'ip': '10.0.2.2', 'port': 8080},
        'endpoints': [
          {'ip': '10.0.2.3', 'port': 8443},
        ],
      },
    ]);

    final subnets = subnetsOf(document);
    expect(subnets.map((subnet) => subnet.name), [
      '10.0.2.0/24',
      '10.0.10.0/24',
      'Other addresses',
    ]);
    expect(_names(subnets.first), {
      '10.0.2.2': ['a', 'web'],
      '10.0.2.3': ['web'],
      '10.0.2.10': ['b'],
    });
    expect(subnets.map((subnet) => subnet.nextFree), [
      '10.0.2.4',
      '10.0.10.2',
      null,
    ]);
  });

  test('searching does not change which address is free', () {
    final document = _document([
      _system('a', ip: '10.0.2.2'),
      _system('nas', ip: '10.0.2.3'),
      {
        'kind': 'Service',
        'name': 'web',
        'network': {'ip': '10.0.2.2', 'port': 8080},
      },
    ]);

    final byName = subnetsOf(document, filter: 'NAS').single;
    expect(_names(byName), {
      '10.0.2.3': ['nas'],
    });
    expect(byName.nextFree, '10.0.2.4');
    expect(_names(subnetsOf(document, filter: ':80').single), {
      '10.0.2.2': ['web'],
    });
    expect(subnetsOf(document, filter: ':22'), isEmpty);
  });

  test('a full network has no free address', () {
    final document = _document([
      for (var host = 2; host < 255; host++)
        _system('h$host', ip: '10.0.2.$host'),
    ]);
    expect(subnetsOf(document).single.nextFree, isNull);
  });
}
