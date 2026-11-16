import 'package:aurora_drilling_report/shared/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Maintient le mode kiosque actif pendant toute la duree de vie de
/// l'application :
///
/// - verrouille la tablette au demarrage de l'application ;
/// - re-verrouille automatiquement chaque fois que l'application revient au
///   premier plan (apres un deverrouillage admin temporaire, ou si quelqu'un
///   est parvenu a la mettre en arriere-plan).
///
/// Place au-dessus de toutes les ecrans via le `builder` du MaterialApp, donc
/// reste monte quelle que soit la navigation.
class KioskController extends ConsumerStatefulWidget {
  const KioskController({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<KioskController> createState() => _KioskControllerState();
}

class _KioskControllerState extends ConsumerState<KioskController>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Verrouille la tablette des le demarrage de l'application.
    Future.microtask(_startKiosk);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _startKiosk() async {
    await ref.read(kioskServiceProvider).startKiosk();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Retour au premier plan : on re-verrouille la tablette.
      _startKiosk();
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
