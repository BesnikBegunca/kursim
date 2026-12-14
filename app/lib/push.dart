import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import 'api.dart';

/// iOS push notifications through Apple (APNs). The native side lives in
/// ios_native/KursimPush.swift and is added to AppDelegate by tool/setup_platforms.sh.
class Push {
  Push._();
  static final Push instance = Push._();

  static const _channel = MethodChannel('kursim/push');
  void Function(Map<String, String> data)? onOpen;
  bool _listening = false;

  /// --dart-define=SCREENSHOTS=true turns push off (no permission dialog in App Store screenshots).
  static const bool screenshots = bool.fromEnvironment('SCREENSHOTS');
  static const bool _screenshots = screenshots;

  bool get supported => Platform.isIOS && !_screenshots;

  void _listen() {
    if (_listening || !supported) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'token':
          await Api.instance.registerDevice(pushToken: call.arguments as String, platform: 'ios');
          break;
        case 'open':
          final data = Map<String, String>.from((call.arguments as Map?) ?? const {});
          await _channel.invokeMethod('ack');
          onOpen?.call(data);
          break;
      }
    });
  }

  /// Asks for permission (the system dialog appears only the first time) and registers.
  Future<bool> enable() async {
    if (!supported) return false;
    _listen();
    try {
      return (await _channel.invokeMethod<bool>('register')) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// granted | denied | unknown
  Future<String> status() async {
    if (!supported) return 'unknown';
    try {
      return (await _channel.invokeMethod<String>('status')) ?? 'unknown';
    } catch (_) {
      return 'unknown';
    }
  }

  /// Call once at startup: re-registers if already allowed, and returns the
  /// notification that launched the app (if any).
  Future<Map<String, String>?> start() async {
    if (!supported) return null;
    _listen();
    if (await status() == 'granted') {
      enable();
    }
    try {
      final m = await _channel.invokeMethod<Map>('initialMessage');
      return m == null ? null : Map<String, String>.from(m);
    } catch (_) {
      return null;
    }
  }
}
