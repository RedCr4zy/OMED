import 'dart:async';

import 'package:flutter/material.dart';

import 'gauntlet.dart';

import 'widgets/background.dart';
import 'widgets/omed_navigation_bar.dart';
import 'constants/colors.dart';
import 'service/audio_service.dart';
import 'service/ble_service.dart';
import 'theme/app_theme.dart';

// =========================================
//              Ecran principal
// =========================================
/// Ecran principal affichant le synthétiseur MIDI et le contrôleur ESP32.
class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

/// Conserve l'etat local des selections et ecoute les services audio/BLE.
class _HomeState extends State<Home> with WidgetsBindingObserver {
  // Instances partagees initialisees au demarrage de l'application.
  final AudioService _audio = AudioService.instance;
  final BleService _ble = BleService.instance;

  // Le bouton maintient la note pendant un court instant; le capteur peut la
  // maintenir plus longtemps. Une note partagee par les deux sources ne s'arrete
  // que lorsque les deux sources l'ont relachee.
  Timer? _noteTimer;
  int? _manualNote;
  int? _sensorNote;
  final Set<int> _playingNotes = {};
  Future<void> _noteOperations = Future<void>.value();

  // Selectionne initialement le Do central (numero MIDI 60).
  int _selectedNote = 60;

  static const int _rawSensorActivationValue = 950;
  static const double _defaultSensorActivationPercent = 50;
  double _sensorActivationPercent = _defaultSensorActivationPercent;

  AudioStatus? _lastAudioStatus;
  bool? _lastCalibrationState;

  /// Convertit un numero MIDI en nom de note français et numero d'octave.
  String _noteName(int midiNote) {
    const names = [
      'Do',
      'Do♯',
      'Ré',
      'Ré♯',
      'Mi',
      'Fa',
      'Fa♯',
      'Sol',
      'Sol♯',
      'La',
      'La♯',
      'Si',
    ];
    return '${names[midiNote % 12]} ${midiNote ~/ 12 - 1}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastAudioStatus = _audio.status;
    _lastCalibrationState = _ble.isCalibrated;
    _audio.addListener(_onAudioChanged);
    _ble.addListener(_onBleChanged);
    _checkSensors();
  }

  /// Evite de reprendre une note manuelle en arriere-plan et resynchronise le
  /// capteur a la reprise de l'application.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSensors();
      _enqueueNoteUpdate();
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _noteTimer?.cancel();
      _manualNote = null;
      _sensorNote = null;
      _playingNotes.clear();
    }
  }

  /// Rafraichit l'etat audio et reprend une note maintenue si le moteur vient
  /// de terminer son initialisation.
  void _onAudioChanged() {
    final becameReady =
        _lastAudioStatus != AudioStatus.ready &&
        _audio.status == AudioStatus.ready;
    _lastAudioStatus = _audio.status;
    if (mounted) setState(() {});
    if (becameReady) _enqueueNoteUpdate();
  }

  /// Suit les seuils du capteur sans reconstruire l'ecran a chaque mesure.
  void _onBleChanged() {
    _checkSensors();
    final isCalibrated = _ble.isCalibrated;
    if (_lastCalibrationState != isCalibrated) {
      _lastCalibrationState = isCalibrated;
      if (mounted) setState(() {});
    }
  }

  /// Joue la note selectionnee pendant 500 ms, sauf si le capteur la maintient.
  void _playNote() {
    final note = _selectedNote;
    _noteTimer?.cancel();
    _manualNote = note;
    _enqueueNoteUpdate();
    _noteTimer = Timer(const Duration(milliseconds: 500), () {
      if (_manualNote == note) {
        _manualNote = null;
        _enqueueNoteUpdate();
      }
    });
  }

  /// Serialise les commandes MIDI pour conserver l'ordre noteOn/noteOff.
  void _enqueueNoteUpdate() {
    _noteOperations = _noteOperations
        .then((_) => _synchronizeNotes())
        .catchError((Object error) {
          debugPrint('MIDI note update failed: $error');
        });
  }

  /// Aligne les notes MIDI actives sur les sources qui les maintiennent.
  Future<void> _synchronizeNotes() async {
    while (true) {
      final desiredNotes = <int>{?_manualNote, ?_sensorNote};

      for (final note in _playingNotes.difference(desiredNotes)) {
        await _audio.noteOff(note);
        _playingNotes.remove(note);
      }

      final latestDesiredNotes = <int>{?_manualNote, ?_sensorNote};
      for (final note in latestDesiredNotes.difference(_playingNotes)) {
        await _audio.noteOn(note);
        _playingNotes.add(note);
      }

      final finalDesiredNotes = <int>{?_manualNote, ?_sensorNote};
      if (_playingNotes.length == finalDesiredNotes.length &&
          _playingNotes.containsAll(finalDesiredNotes)) {
        return;
      }
    }
  }

  /// Change de preset sans perdre une note que le capteur maintient.
  Future<void> _selectPreset(AudioPreset preset) {
    _noteTimer?.cancel();
    _manualNote = null;
    final operation = _noteOperations.then((_) async {
      await _audio.selectPreset(preset);
      _playingNotes.clear();
      await _synchronizeNotes();
    });
    _noteOperations = operation.catchError((Object error) {
      debugPrint('MIDI preset selection failed: $error');
    });
    return _noteOperations;
  }

  /// Maintient la note tant que le capteur GPIO33 depasse son seuil.
  void _checkSensors() {
    final isFlexed = _ble.isCalibrated
        ? (_ble.calibratedSensorValues['gpio33'] ?? 0) >=
              _sensorActivationPercent
        : (_ble.sensorValues['gpio33'] ?? 0) >= _rawSensorActivationValue;
    final nextNote = isFlexed ? _selectedNote : null;
    if (_sensorNote != nextNote) {
      _sensorNote = nextNote;
      _enqueueNoteUpdate();
    }
  }

  /// Execute une commande asynchrone et laisse les services afficher l'erreur.
  ///
  /// Une reconstruction locale permet de rafraichir l'interface apres la
  /// mise a jour de l'etat d'erreur. L'erreur ne remonte pas jusqu'a Flutter,
  /// car le service associe conserve le message a afficher.
  Future<void> _run(Future<void> operation) async {
    try {
      await operation;
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    // Termine les commandes en attente puis coupe les notes avant de quitter.
    _noteTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _manualNote = null;
    _sensorNote = null;
    _audio.removeListener(_onAudioChanged);
    _ble.removeListener(_onBleChanged);
    unawaited(
      _noteOperations
          .then((_) => _audio.stopAllNotes())
          .catchError(
            (Object error) =>
                debugPrint('Stop notes on screen disposal failed: $error'),
          ),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // =========================================
    //       Mise en page de l'ecran principal
    // =========================================
    // Le fond decoratif deborde volontairement; SafeArea protege le contenu
    // interactif et la largeur maximale garde les cartes lisibles sur desktop.

    return Scaffold(
      bottomNavigationBar: OmedNavigationBar(
        selectedIndex: 0,
        onDestinationSelected: (index) {
          if (index != 1) return;
          final reduceMotion = MediaQuery.of(context).disableAnimations;
          Navigator.of(context).push(
            PageRouteBuilder<void>(
              pageBuilder: (context, animation, secondaryAnimation) =>
                  const GauntletTab(),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) {
                    final curvedAnimation = animation.drive(
                      CurveTween(curve: Curves.easeOutCubic),
                    );
                    return FadeTransition(
                      opacity: curvedAnimation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.025, 0),
                          end: Offset.zero,
                        ).animate(curvedAnimation),
                        child: child,
                      ),
                    );
                  },
              transitionDuration: reduceMotion
                  ? Duration.zero
                  : AppTheme.standardMotion,
              reverseTransitionDuration: reduceMotion
                  ? Duration.zero
                  : AppTheme.standardMotion,
            ),
          );
        },
      ),
      backgroundColor: AppColors.background,
      body: OmedBackground(
        animated: true,
        live: false,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final pagePadding = constraints.maxWidth < 480
                  ? AppTheme.compactPagePadding
                  : AppTheme.pagePadding;
              return Center(
                child: Padding(
                  padding: EdgeInsetsGeometry.all(pagePadding),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppTheme.contentMaxWidth,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: _buildAudioControls(),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // =========================================
  //       Carte du synthetiseur MIDI
  // =========================================
  /// Construit les controles du moteur, du preset, de la note et de lecture.
  Widget _buildAudioControls() {
    final audioReady = _audio.status == AudioStatus.ready;
    final motionDuration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : AppTheme.standardMotion;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.cardPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Etat du moteur et indication de progression lors du chargement.
            Text(
              'Synthétiseur MIDI',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: motionDuration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: Text(_audioStatusLabel, key: ValueKey(_audio.status)),
            ),
            if (_audio.status == AudioStatus.initializing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_audio.errorMessage case final message?) ...[
              const SizedBox(height: 10),
              _ErrorText(message),
            ],
            if (_audio.status == AudioStatus.error) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => unawaited(_run(_audio.initialize())),
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
            if (audioReady) ...[
              const SizedBox(height: 18),

              // Selection du preset SoundFont. Changer d'instrument arrete les notes.
              DropdownButtonFormField<AudioPreset>(
                key: ValueKey('audio-${_audio.presets.length}'),
                initialValue: _audio.selectedPreset,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Instrument',
                  border: OutlineInputBorder(),
                ),
                items: _audio.presets.map((preset) {
                  return DropdownMenuItem<AudioPreset>(
                    value: preset,
                    child: Text(
                      '${preset.name} (banque ${preset.bank}, programme ${preset.program})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (preset) {
                  if (preset != null) {
                    unawaited(_run(_selectPreset(preset)));
                  }
                },
              ),
              const SizedBox(height: 14),

              // Limite la selection aux notes MIDI 36 a 84, puis affiche leur nom.
              DropdownButtonFormField<int>(
                key: const ValueKey('midi-note'),
                initialValue: _selectedNote,
                decoration: const InputDecoration(
                  labelText: 'Note MIDI',
                  border: OutlineInputBorder(),
                ),
                items: List.generate(49, (index) => index + 36).map((note) {
                  return DropdownMenuItem<int>(
                    value: note,
                    child: Text('$note — ${_noteName(note)}'),
                  );
                }).toList(),
                onChanged: (note) {
                  if (note != null) {
                    _noteTimer?.cancel();
                    _manualNote = null;
                    setState(() {
                      _selectedNote = note;
                    });
                    _checkSensors();
                    _enqueueNoteUpdate();
                  }
                },
              ),
              const SizedBox(height: 16),

              // Demarre la note choisie; elle sera arretee automatiquement.
              ElevatedButton.icon(
                onPressed: _playNote,
                icon: const Icon(Icons.music_note),
                label: const Text('Jouer la note'),
              ),
              const SizedBox(height: 8),
              Text(
                _ble.isCalibrated
                    ? 'GPIO33 déclenche la note à partir de '
                          '${_sensorActivationPercent.round()} % de flexion.'
                    : 'GPIO33 déclenche la note à partir de '
                          '$_rawSensorActivationValue / 4095 (avant calibration).',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (_ble.isCalibrated) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.tune, color: AppColors.secondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sensibilité du contrôleur',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      '${_sensorActivationPercent.round()} %',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ],
                ),
                Slider(
                  min: 10,
                  max: 90,
                  divisions: 8,
                  value: _sensorActivationPercent,
                  label: '${_sensorActivationPercent.round()} %',
                  semanticFormatterCallback: (value) =>
                      '${value.round()} % de flexion',
                  onChanged: (value) {
                    setState(() => _sensorActivationPercent = value);
                    _checkSensors();
                  },
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// Traduit l'etat du moteur audio en texte lisible pour l'utilisateur.
  String get _audioStatusLabel => switch (_audio.status) {
    AudioStatus.uninitialized => 'En attente du moteur audio.',
    AudioStatus.initializing => 'Chargement de FluidSynth et du SoundFont…',
    AudioStatus.ready =>
      '${_audio.presets.length} instruments prêts avec FluidSynth.',
    AudioStatus.error => 'Le moteur audio n’a pas pu démarrer.',
  };
}

// =========================================
//       Message d'erreur selectionnable
// =========================================
/// Affiche un message d'erreur copiable pour faciliter le diagnostic.
class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    // Le texte selectionnable permet de copier les details techniques.
    return SelectableText(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
  }
}
