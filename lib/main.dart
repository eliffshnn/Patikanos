import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/favorites.dart';
import 'data/route_photos.dart';
import 'data/user_service.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Uygulamaya gömülü yazı tiplerinin lisansları (SIL OFL), "Lisanslar" sayfasında görünür.
  LicenseRegistry.addLicense(() async* {
    for (final family in [AppFonts.serif, AppFonts.sans]) {
      yield LicenseEntryWithLineBreaks([family], await rootBundle.loadString('assets/fonts/OFL-$family.txt'));
    }
    // Rota fotoğrafları (Wikimedia Commons): çeken kişi ve lisans
    yield LicenseEntryWithLineBreaks(['Rota fotoğrafları'], await RoutePhotos.licenseText());
  });
  final onboarded = await Session.load();
  Favorites.init(); // beklemeden: sunucudan çekme arka planda sürer
  runApp(MyApp(onboarded: onboarded));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.onboarded = true});

  /// false ise uygulama onboarding ile açılır (yalnızca ilk açılışta).
  final bool onboarded;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Patikanos',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: onboarded ? const HomeScreen() : const OnboardingScreen(),
    );
  }
}
