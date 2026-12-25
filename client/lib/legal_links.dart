// Strony prawne gry (repo paper-fighters-lp) i ich otwieranie w przeglądarce.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ui/notebook.dart';

const _site = 'https://paperfighters.com';

final privacyPolicyUrl = Uri.parse('$_site/privacy');
final termsUrl = Uri.parse('$_site/terms');

/// Otwiera [uri] w przeglądarce, a gdy się nie da, pokazuje adres. [openLink] podstawiają testy.
Future<void> openPage(BuildContext context, Uri uri, {Future<bool> Function(Uri)? openLink}) async {
  var opened = false;
  try {
    opened = await (openLink ?? _browser)(uri);
  } catch (e) {
    if (kDebugMode) debugPrint('Link: ${e.runtimeType}');
  }
  if (!opened && context.mounted) {
    await showNote(context, title: 'Could not open the page', message: 'Visit $uri in your browser.');
  }
}

Future<bool> _browser(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
