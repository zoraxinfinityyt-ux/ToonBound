import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';

/// The Android download page only makes sense in the browser build.
bool get showAndroidAppLink => kIsWeb;

/// Opens /download/ on the same site the web app is served from.
Future<void> openAndroidDownloadPage() async {
  final page = Uri.base.removeFragment().resolve('download/');
  await launchUrl(page, webOnlyWindowName: '_self');
}

/// Compact "Get the Android app" link for the welcome screen.
class GetAndroidAppLink extends StatelessWidget {
  const GetAndroidAppLink({super.key});

  @override
  Widget build(BuildContext context) {
    if (!showAndroidAppLink) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: openAndroidDownloadPage,
      icon: const Icon(Icons.android_rounded, size: 20),
      label: Text(context.l10n.getAndroidApp),
    );
  }
}
