import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Tip-jar page (Razorpay, Ko-fi, ...). The "Support ToonBound" entry in Settings
/// is hidden while this is empty. It's a public page, so a constant is fine.
const kSupportUrl = 'https://razorpay.me/@saranshdash';

/// Web only: Google Play requires its own billing for payments made from inside
/// an app it distributes, so the Android build never links to an outside tip page.
bool get showSupportLink => kIsWeb && kSupportUrl.isNotEmpty;

/// Opens the tip page in a new browser tab.
Future<void> openSupportPage() =>
    launchUrl(Uri.parse(kSupportUrl), mode: LaunchMode.externalApplication);
