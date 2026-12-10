import 'package:classes/services/network_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('NetworkService', () {
    test('checkConnection returns true for wifi and false for none', () async {
      var nextResult = 'wifi';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'check') {
          return nextResult;
        }
        return null;
      });

      final service = NetworkService();
      expect(await service.checkConnection(), isTrue);
      expect(service.isConnected, isTrue);

      nextResult = 'none';
      expect(await service.checkConnection(), isFalse);
      expect(service.isConnected, isFalse);
    });

    test('initialize sets isConnected to false when connectivity check throws',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'ERR', message: 'Plugin failure');
      });

      final service = NetworkService();
      await service.initialize();
      expect(service.isConnected, isFalse);
    });

    test('networkServiceProvider provides the NetworkService singleton', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final service = container.read(networkServiceProvider);
      expect(service, same(NetworkService()));
    });
  });
}
