import 'package:url_launcher/url_launcher.dart';

/// Tip-jar page (Ko-fi, Buy Me a Coffee, ...). The "Support ToonBound" entry in
/// Settings is hidden while this is empty. It's a public page, so a constant is fine.
const kSupportUrl = '';

bool get showSupportLink => kSupportUrl.isNotEmpty;

/// Opens the tip page in the browser (outside the app on Android).
Future<void> openSupportPage() =>
    launchUrl(Uri.parse(kSupportUrl), mode: LaunchMode.externalApplication);
