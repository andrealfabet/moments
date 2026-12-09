import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/gallery/gallery_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en');
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  _registerAssetLicenses();
  runApp(const MomentsApp());
  // Keeps the gallery index current; it handles app resume itself
  // (spec 022).
  GallerySync.instance.start();
}

/// Adds bundled asset licenses to the "View licenses" page (Credits).
void _registerAssetLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'OpenMoji',
    ], await rootBundle.loadString('assets/openmoji/LICENSE.txt'));
    yield LicenseEntryWithLineBreaks([
      'Space Grotesk',
    ], await rootBundle.loadString('assets/fonts/SpaceGrotesk-OFL.txt'));
  });
}
