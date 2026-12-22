// Atrapa natywnej strony google_mobile_ads: reklamy i formularz zgody (UMP).

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart' show instanceManager;
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ump/consent_form_impl.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';

/// Zapisuje wywołania i odsyła zdarzenia reklam. Domyślnie zgoda nie jest wymagana i reklamy wolno ładować.
class FakeSdk {
  final calls = <MethodCall>[];

  bool canRequestAds = true;
  bool formRequired = false;
  bool privacyOptionsRequired = false;

  /// Brak sieci albo formularza na koncie AdMob.
  bool updateFails = false;

  /// Ustawione = formularz wczytuje się, dopóki test go nie dokończy.
  Completer<void>? formLoading;

  /// Co gracz robi w formularzu zgody i w oknie zmiany zgody.
  void Function()? onForm;

  static const _ump = MethodChannel('plugins.flutter.io/google_mobile_ads/ump', StandardMethodCodec(_codec));
  static const _codec = _UmpCodec();

  TestDefaultBinaryMessenger get _messenger => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(instanceManager.channel, (call) async {
      calls.add(call);
      if (call.method == 'MobileAds#initialize') return InitializationStatus(const {});
      return null;
    });
    _messenger.setMockMethodCallHandler(_ump, _consent);
    _messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async => null);
  }

  Future<Object?> _consent(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'ConsentInformation#requestConsentInfoUpdate':
        if (updateFails) throw PlatformException(code: '2', message: 'offline');
        return null;
      case 'ConsentInformation#getConsentStatus':
        return formRequired ? 2 : 1; // Android: 2 = required, 1 = notRequired
      case 'ConsentInformation#isConsentFormAvailable':
        return formRequired;
      case 'UserMessagingPlatform#loadConsentForm':
        await formLoading?.future;
        return ConsentFormImpl(1);
      case 'ConsentForm#show':
      case 'UserMessagingPlatform#showPrivacyOptionsForm':
        onForm?.call();
        return null;
      case 'ConsentInformation#canRequestAds':
        return canRequestAds;
      case 'ConsentInformation#getPrivacyOptionsRequirementStatus':
        return privacyOptionsRequired ? 1 : 0;
    }
    return null;
  }

  int count(String method) => calls.where((c) => c.method == method).length;

  int lastId(String method) => (calls.lastWhere((c) => c.method == method).arguments as Map)['adId'] as int;

  Future<void> send(int adId, String event, [Map<String, Object?> extra = const {}]) => _messenger.handlePlatformMessage(
      instanceManager.channel.name,
      instanceManager.channel.codec.encodeMethodCall(
          MethodCall('onAdEvent', <String, Object?>{'adId': adId, 'eventName': event, ...extra})),
      (_) {});
}

/// Kodek wtyczki nie ma stałego konstruktora, a kanał atrapy ma być stały.
class _UmpCodec extends StandardMessageCodec {
  const _UmpCodec();

  @override
  void writeValue(WriteBuffer buffer, dynamic value) => UserMessagingCodec().writeValue(buffer, value);

  @override
  dynamic readValueOfType(dynamic type, ReadBuffer buffer) => UserMessagingCodec().readValueOfType(type, buffer);
}
