import 'package:flutter/material.dart';

import 'dart:async';

import 'constants/colors.dart';

import 'widgets/background.dart';
import 'widgets/omed_navigation_bar.dart';
import 'service/ble_service.dart';
import 'theme/app_theme.dart';

class GauntletTab extends StatefulWidget {
  const GauntletTab({super.key});

  @override
  State<GauntletTab> createState() => GauntletTabState();
}

class GauntletTabState extends State<GauntletTab> {
  final BleService _ble = BleService.instance;

  bool _isCalibrationDialogVisible = false;
  bool _hasStartedScan = false;

  /// La calibration reste volontaire : l'utilisateur choisit quand la lancer.
  void _showCalibrationDialog() {
    if (!mounted || _isCalibrationDialogVisible) return;

    _isCalibrationDialogVisible = true;

    var currentStep = 0;
    var isBusy = false;
    String? stepError;

    const steps = [
      {
        'title': 'Bienvenue',
        'description':
            'Votre contrôleur est connecté, mais il nécessite une calibration.\n\n'
            'Nous allons procéder en quelques étapes. Les cinq capteurs '
            'seront calibrés en même temps.',
        'button': 'Commencer',
      },
      {
        'title': 'Étape 2 : Doigts tendus',
        'description':
            'Une fois le gant bien installé, tendez tous les doigts.\n\n'
            "Restez dans cette position (en restant confortable) pendant la mesure.",
        'button': 'Mesurer',
      },
      {
        'title': 'Étape 3 : Doigts pliés',
        'description':
            'Maintenant, pliez tous les doigts à fond (poing fermé).\n\n'
            "Restez dans cette position (en restant confortable) pendant la mesure.",
        'button': 'Mesurer',
      },
      {
        'title': 'Étape 4 : Finalisation',
        'description':
            'La calibration est terminée.\n\n'
            'Appuyez sur terminer pour valider la procédure.',
        'button': 'Terminer',
      },
    ];

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final step = steps[currentStep];

            Future<void> onNext() async {
              if (currentStep == 1 || currentStep == 2) {
                setDialogState(() {
                  isBusy = true;
                  stepError = null;
                });
                // Chaque capture moyenne les mesures des 5 capteurs ~1 s.
                final error = currentStep == 1
                    ? await _ble.calibrateFlexMin()
                    : await _ble.calibrateFlexMax();
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  isBusy = false;
                  if (error == null) {
                    currentStep++;
                  } else {
                    stepError = error;
                  }
                });
              } else if (currentStep < 3) {
                setDialogState(() => currentStep++);
              } else {
                Navigator.of(dialogContext).pop();
              }
            }

            return AlertDialog(
              backgroundColor: AppColors.background,
              title: Text(step['title']!),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Indicateur des 4 étapes
                  Row(
                    children: List.generate(4, (index) {
                      return Expanded(
                        child: Container(
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: index <= currentStep
                                ? AppColors.primary
                                : AppColors.outline,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    step['description']!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (isBusy) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ],
                  if (stepError case final message?) ...[
                    const SizedBox(height: 16),
                    _ErrorText(message),
                  ],
                ],
              ),
              actions: [
                // Permet de refaire la mesure "doigts tendus" si besoin.
                if (currentStep >= 2 && currentStep < 3)
                  TextButton(
                    onPressed: isBusy
                        ? null
                        : () => setDialogState(() {
                            currentStep = 1;
                            stepError = null;
                          }),
                    child: const Text('Recommencer'),
                  ),
                ElevatedButton(
                  onPressed: isBusy ? null : () => unawaited(onNext()),
                  child: Text(isBusy ? 'Mesure en cours…' : step['button']!),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      _isCalibrationDialogVisible = false;
    });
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
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: OmedNavigationBar(
        selectedIndex: 1,
        onDestinationSelected: (index) {
          if (index == 0) Navigator.pop(context);
        },
      ),
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final pagePadding = constraints.maxWidth < 480
              ? AppTheme.compactPagePadding
              : AppTheme.pagePadding;
          return OmedBackground(
            animated: true,
            live: false,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppTheme.contentMaxWidth,
                  ),
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_ble]),
                    builder: (context, _) => SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        pagePadding,
                        pagePadding,
                        pagePadding,
                        40,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'OMED',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 40,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 28),
                          _buildBleControls(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Une barre par capteur : valeur calibrée (%) si le gant est calibré,
  /// sinon valeur brute ADC rapportée à 4095.
  List<_BarData> _buildBarData() {
    return [
      for (final id in BleService.sensorIds)
        if (_ble.isCalibrated)
          _BarData(
            label: _sensorLabel(id),
            level: (_ble.calibratedSensorValues[id] ?? 0) / 100,
            caption: '${(_ble.calibratedSensorValues[id] ?? 0).round()}%',
          )
        else
          _BarData(
            label: _sensorLabel(id),
            level: (_ble.sensorValues[id] ?? 0) / 4095,
            caption: '${_ble.sensorValues[id] ?? '-'}',
          ),
    ];
  }

  static String _sensorLabel(String id) => id.replaceFirst('gpio', 'G');

  Widget _buildBleControls() {
    final isScanning = _ble.status == BleStatus.scanning;
    final isConnected = _ble.status == BleStatus.connected;
    final canScan =
        _ble.status == BleStatus.ready || _ble.status == BleStatus.error;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Contrôleur ESP32',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(_bleStatusLabel),
            if (isConnected && !_ble.hasAllSensors) ...[
              const SizedBox(height: 12),
              Text(
                'Connexion établie, en attente des cinq capteurs. '
                'Vérifiez le firmware si les valeurs n’arrivent pas.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (isConnected && _ble.hasAllSensors) ...[
              const SizedBox(height: 16),
              Text(
                _ble.isCalibrated
                    ? 'Flexion des capteurs (%)'
                    : 'Valeurs brutes (non calibré)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (_ble.isCalibrated) ...[
                const SizedBox(height: 8),
                _SensorChart(
                  series: [
                    for (final id in BleService.sensorIds)
                      List<double>.of(_ble.calibratedHistory[id]!),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              _SensorBars(bars: _buildBarData()),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _showCalibrationDialog,
                icon: const Icon(Icons.tune),
                label: const Text('Calibrer'),
              ),
            ],
            if (_ble.errorMessage case final message?) ...[
              const SizedBox(height: 10),
              _ErrorText(message),
            ],
            const SizedBox(height: 12),

            // Le bouton propose une deconnexion si un appareil est actif,
            // sinon il demarre ou arrete la recherche BLE.
            if (isConnected)
              OutlinedButton.icon(
                onPressed: () => unawaited(_run(_ble.disconnect())),
                icon: const Icon(Icons.bluetooth_disabled),
                label: const Text('Déconnecter'),
              )
            else
              OutlinedButton.icon(
                onPressed: isScanning
                    ? () => unawaited(_run(_ble.stopScan()))
                    : canScan
                    ? () {
                        setState(() => _hasStartedScan = true);
                        unawaited(_run(_ble.startScan()));
                      }
                    : null,
                icon: Icon(isScanning ? Icons.stop : Icons.bluetooth_searching),
                label: Text(isScanning ? 'Arrêter la recherche' : 'Rechercher'),
              ),
            if (isScanning) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            if (!isScanning && _ble.devices.isEmpty && canScan) ...[
              const SizedBox(height: 12),
              Text(
                _hasStartedScan
                    ? 'Aucun contrôleur trouvé. Vérifiez qu’il est allumé, puis réessayez.'
                    : 'Lancez une recherche pour détecter un contrôleur OMED.',
              ),
            ],
            if (_ble.devices.isNotEmpty) ...[
              const SizedBox(height: 12),

              // Une ligne par appareil trouve, avec puissance du signal et
              // action de connexion desactivee pendant les transitions.
              for (final device in _ble.devices)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bluetooth),
                  title: Text(device.name),
                  subtitle: Text(
                    '${device.id}${device.rssi == null ? '' : ' · ${device.rssi} dBm'}',
                  ),
                  trailing: isConnected && _ble.connectedDeviceId == device.id
                      ? const Icon(Icons.check_circle)
                      : IconButton(
                          tooltip: 'Connecter',
                          onPressed:
                              isScanning ||
                                  _ble.status == BleStatus.connecting ||
                                  _ble.status == BleStatus.disconnecting ||
                                  isConnected
                              ? null
                              : () => unawaited(_run(_ble.connect(device))),
                          icon: const Icon(Icons.link),
                        ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Traduit l'etat de la liaison BLE en texte d'interface.
  String get _bleStatusLabel => switch (_ble.status) {
    BleStatus.checking => 'Vérification du Bluetooth…',
    BleStatus.unavailable => 'Bluetooth indisponible.',
    BleStatus.ready => 'Prêt à rechercher le service OMED.',
    BleStatus.scanning => 'Recherche d’un contrôleur OMED pendant 15 secondes…',
    BleStatus.connecting => 'Connexion au contrôleur…',
    BleStatus.disconnecting => 'Déconnexion du contrôleur…',
    BleStatus.connected => 'Connecté : ${_ble.connectedDeviceId}',
    BleStatus.error => 'Une erreur Bluetooth est survenue.',
  };
}

// =========================================
//        Visualisations des 5 capteurs
// =========================================

/// Couleur de chaque courbe, dans l'ordre de [BleService.sensorIds].
const List<Color> _sensorColors = [
  AppColors.primary,
  AppColors.secondary,
  AppColors.warning,
  AppColors.success,
  AppColors.accent,
];

/// Courbes superposees des valeurs calibrees (0..100 %) des cinq capteurs.
class _SensorChart extends StatelessWidget {
  const _SensorChart({required this.series});

  /// Une liste de valeurs par capteur, dans l'ordre de [BleService.sensorIds].
  final List<List<double>> series;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Graphique de la flexion des cinq capteurs',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.outline),
            ),
            child: CustomPaint(
              painter: _SensorChartPainter(series),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 8),
          // Legende : pastille de couleur + nom du capteur.
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            children: [
              for (var i = 0; i < BleService.sensorIds.length; i++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _sensorColors[i],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      GauntletTabState._sensorLabel(BleService.sensorIds[i]),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Peint la grille (0, 25, 50, 75, 100 %) puis une courbe par capteur.
class _SensorChartPainter extends CustomPainter {
  _SensorChartPainter(this.series);

  final List<List<double>> series;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppColors.outline
      ..strokeWidth = 1;

    for (var i = 0; i <= 4; i++) {
      final y = size.height - (i / 4 * size.height);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (var s = 0; s < series.length; s++) {
      final values = series[s];
      if (values.length < 2) continue;

      final linePaint = Paint()
        ..color = _sensorColors[s % _sensorColors.length]
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final x = i * size.width / (values.length - 1);
        final y = size.height - values[i].clamp(0, 100) / 100 * size.height;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, linePaint);
    }
  }

  // Les listes sont copiees a chaque build : on repeint toujours.
  @override
  bool shouldRepaint(covariant _SensorChartPainter oldDelegate) => true;
}

/// Donnees d'une barre : nom du capteur, niveau (0..1) et texte affiche.
class _BarData {
  const _BarData({
    required this.label,
    required this.level,
    required this.caption,
  });

  final String label;
  final double level;
  final String caption;
}

/// Une barre verticale par capteur, de hauteur proportionnelle a [_BarData.level].
class _SensorBars extends StatelessWidget {
  const _SensorBars({required this.bars});

  final List<_BarData> bars;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < bars.length; i++)
          Expanded(
            child: Semantics(
              label: 'Capteur ${bars[i].label}',
              value: bars[i].caption,
              child: ExcludeSemantics(
                child: Column(
                  children: [
                    SizedBox(
                      height: 112,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          alignment: Alignment.bottomCenter,
                          heightFactor: bars[i].level.clamp(0.0, 1.0),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: _sensorColors[i % _sensorColors.length],
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      bars[i].label,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      bars[i].caption,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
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
