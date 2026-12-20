// Bibliotheques Dart pour les operations asynchrones et les tests de plateforme.
import 'dart:async';

// Services Flutter et integration de l'authentification Supabase.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Ecrans principaux et services partages de l'application.
import 'home.dart';
import 'gauntlet.dart';
import 'service/audio_service.dart';
import 'service/ble_service.dart';
import 'welcome.dart';
import 'theme/app_theme.dart';

/// Point d'entree de l'application.
///
/// Charge d'abord la configuration locale, puis initialise Supabase avant
/// d'afficher l'interface. Le fichier `lib/.env.local` doit exister localement
/// et fournir `supabaseUrl` ainsi que `supabasePublishableKey`.
///
/// Exemple de contenu attendu dans ce fichier. Comme ce fichier est embarque
/// dans l'application, il ne doit contenir que des valeurs publiques.
/// ```dotenv
/// supabaseUrl=https://exemple.supabase.co
/// supabasePublishableKey=votre-cle-publiable
/// ```
Future<void> main() async {
  // Initialise le pont Flutter avant d'utiliser les plugins natifs.
  WidgetsFlutterBinding.ensureInitialized();

  // Charge la configuration depuis le fichier local embarqué comme asset.
  await dotenv.load(fileName: 'lib/.env.local');

  final supabaseUrl = dotenv.env['supabaseUrl'];
  final supabaseKey = dotenv.env['supabasePublishableKey'];
  if (supabaseUrl == null ||
      supabaseUrl.isEmpty ||
      supabaseUrl.contains('votre-projet') ||
      supabaseKey == null ||
      supabaseKey.isEmpty ||
      supabaseKey.contains('votre-cle')) {
    throw StateError(
      'Configuration Supabase manquante ou invalide dans lib/.env.local.',
    );
  }

  // Configure le client Supabase utilise ensuite par l'authentification.
  // PKCE protege le retour OAuth en separant l'autorisation de l'echange du code.
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabaseKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  // Affiche le widget racine uniquement apres l'initialisation des services.

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MainApp());
}

// =========================================
//                 Application
// =========================================
/// Widget racine : conserve les ecouteurs globaux pendant la vie de l'application.
class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

/// Gere les services partages, les liens OAuth et le cycle de vie Flutter.
class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  // Les services sont des singletons : l'ecran d'accueil utilise les memes instances.
  final AudioService _audio = AudioService.instance;
  final BleService _ble = BleService.instance;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  // Supabase gere les liens OAuth; cet abonnement rafraichit l'interface.
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();

    //print(GauntletTab.isConnected);


    // Enregistre ce widget pour recevoir les changements d'etat de l'application.
    WidgetsBinding.instance.addObserver(this);

    // Demarre le moteur MIDI et verifie la disponibilite du Bluetooth sans
    // retarder l'affichage initial de l'interface.
    unawaited(_audio.initialize());
    unawaited(_ble.initialize());

    // Met a jour l'interface et ferme les formulaires apres une connexion.
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      authState,
    ) {
      if (!mounted) return;
      setState(() {});
      if (authState.event == AuthChangeEvent.signedIn &&
          authState.session != null) {
        _navigatorKey.currentState?.pushNamedAndRemoveUntil(
          '/home',
          (_) => false,
        );
      }
    });

  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

      unawaited(_ble.initialize());
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(
        _audio.stopAllNotes().catchError(
          (Object error) => debugPrint('Unable to stop notes on pause: $error'),
        ),
      );
    }
  }

  @override
  void dispose() {
    // Retire l'observateur et libere les ecouteurs associes a ce widget.
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();

    // Les fermetures des moteurs sont asynchrones; elles sont lancees sans
    // bloquer dispose et leurs erreurs sont envoyees aux journaux Flutter.
    unawaited(
      _audio.shutdown().catchError(
        (Object error) => debugPrint('Audio shutdown failed: $error'),
      ),
    );
    unawaited(
      _ble.shutdown().catchError(
        (Object error) => debugPrint('Bluetooth shutdown failed: $error'),
      ),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // =========================================
    //            Configuration generale
    // =========================================
    // Le choix de l'ecran depend de la session actuellement connue de Supabase.
    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'OMED',
      theme: AppTheme.dark,


      // Une session valide ouvre directement l'accueil; sinon, affiche la connexion.
      //Version finale
      /*home: Supabase.instance.client.auth.currentSession != null
          ? Home()
          : Welcome(),*/
        //Pour éviter la connexion
        /*home: Supabase.instance.client.auth.currentSession != null
          ? GauntletTab.isConnected ? Home() : GauntletTab()
          : Welcome(),*/
      //Forcer la connexion
      home: Welcome(),
      // Route nommee utilisee apres une authentification reussie.
      initialRoute: '/',
      routes: {
        '/home': (context) =>
            Home(),
        '/gauntlet': (context) => GauntletTab(),
      },
    );
  }
}
