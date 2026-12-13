import 'package:flutter/services.dart';

class NativeEffectService {
  static const MethodChannel _channel =
      MethodChannel('nl.christmaspremium.hue/service');

  static Future<bool> isRunning() async {
    try {
      return await _channel.invokeMethod<bool>('status') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> start({
    required String bridgeIp,
    required String username,
    required double speed,
    required bool mix,
  }) async {
    await _channel.invokeMethod<void>('start', {
      'bridgeIp': bridgeIp,
      'username': username,
      'speed': speed,
      'mix': mix,
    });
  }

  static Future<void> update({
    required String bridgeIp,
    required String username,
    required double speed,
    required bool mix,
  }) async {
    await _channel.invokeMethod<void>('configure', {
      'bridgeIp': bridgeIp,
      'username': username,
      'speed': speed,
      'mix': mix,
    });
  }

  static Future<void> stop() async {
    await _channel.invokeMethod<void>('stop');
  }
}
