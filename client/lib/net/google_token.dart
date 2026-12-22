// Token Google do powiązania konta (ADR 0013). Klient nie zapisuje niczego z konta Google, a serwer tylko
// jego identyfikator.

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Klient OAuth typu Web z projektu Google Cloud `paper-square-fighters`: dla niego Google wystawia token,
/// który sprawdza Nakama. Identyfikator jest publiczny.
const _serverClientId = '57045877168-7jlenjb2qpf63pcn7212k95becpt3u3o.apps.googleusercontent.com';

/// Pyta gracza o konto Google i zwraca token; null = gracz zrezygnował.
typedef GoogleTokenProvider = Future<String?> Function();

/// null tam, gdzie logowania Google nie ma: na razie działa tylko na Androidzie (ADR 0003).
GoogleTokenProvider? get appGoogleToken =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? _askForToken : null;

bool _initialized = false;

Future<String?> _askForToken() async {
  final google = GoogleSignIn.instance;
  if (!_initialized) {
    await google.initialize(serverClientId: _serverClientId);
    _initialized = true;
  }
  try {
    final token = (await google.authenticate()).authentication.idToken;
    if (token == null) throw StateError('Google returned no ID token');
    await google.signOut(); // następnym razem gracz znowu wybiera konto
    return token;
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled) return null;
    rethrow;
  }
}
