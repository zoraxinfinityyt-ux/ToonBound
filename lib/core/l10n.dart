import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

export '../l10n/app_localizations.dart';

/// Languages offered in Settings. `null` follows the device.
const appLanguages = <(String? code, String name)>[
  (null, ''),
  ('en', 'English'),
  ('hi', 'हिन्दी'),
  ('ja', '日本語'),
];

AppLocalizations _current = lookupAppLocalizations(const Locale('en'));

/// Strings for the active language, for code without a BuildContext (enum
/// labels, models). Kept in sync by the MaterialApp builder; the whole tree
/// rebuilds when the language changes, so reads are always current.
AppLocalizations get tr => _current;

void setCurrentL10n(AppLocalizations l) => _current = l;

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
