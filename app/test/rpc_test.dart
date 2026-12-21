import 'package:flutter_test/flutter_test.dart';
import 'package:smolflock_app/rpc.dart';

void main() {
  test('a worker on this device or the local network is fine', () {
    for (final endpoint in [
      '127.0.0.1:50052',
      '192.168.68.50:50052',
      '10.0.0.7:1',
      '172.20.1.2:65535',
      '[::1]:50052',
      '[fd12::5]:50052',
      '169.254.3.4:50052',
    ]) {
      expect(
        () => checkRpcEndpoint(endpoint),
        returnsNormally,
        reason: endpoint,
      );
    }
  });

  test('anything else is refused, because RPC has no password', () {
    for (final endpoint in [
      '8.8.8.8:50052',
      '172.32.0.1:50052',
      '[2001:db8::1]:50052',
      'example.com:50052',
      'phone.local:50052',
      '127.0.0.1',
      '127.0.0.1:0',
      '127.0.0.1:70000',
      '',
    ]) {
      expect(
        () => checkRpcEndpoint(endpoint),
        throwsArgumentError,
        reason: endpoint,
      );
    }
  });
}
