import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service de gestion du mode kiosque (verrouillage de la tablette sur
/// l'application).
///
/// Deux niveaux, gere automatiquement par le cote natif Android :
///
/// 1. **Kiosque complet** : si la tablette a ete provisionnee "device owner"
///    (commande ADB, voir README_DOC.md), le verrouillage est total et
///    silencieux : au demarrage de la tablette seule l'application s'ouvre,
///    les boutons Accueil / Recents / notifications sont bloques. La seule
///    sortie possible est l'option admin avec code PIN.
///
/// 2. **Epinglage simple** : sinon, l'application s'epingle par-dessus tout
///    le reste (confirmation Android a la premiere activation). Sortie
///    theorique par le geste Récents + Retour : l'application se re-verrouille
///    automatiquement a son retour au premier plan.
///
/// Tout est dialogue avec le code natif (MainActivity.kt) via la
/// MethodChannel `kiosk_channel`. Sur les plateformes non-Android (PC de
/// developpement), toutes les methodes ne font rien.
class KioskService {
  static const _channel = MethodChannel('kiosk_channel');

  /// Verrouille la tablette sur l'application (appele au demarrage de l'app
  /// et chaque fois que l'application revient au premier plan).
  Future<void> startKiosk() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('startKiosk');
    } catch (e) {
      debugPrint('KioskService.startKiosk echec: $e');
    }
  }

  /// Deverrouille le kiosque SANS quitter l'application (appele apres
  /// validation du code admin : mode maintenance temporaire).
  Future<void> stopKiosk() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stopKiosk');
    } catch (e) {
      debugPrint('KioskService.stopKiosk echec: $e');
    }
  }

  /// Quitte completement l'application et rend la tablette normale
  /// (appele apres validation du code admin : option "Quitter").
  Future<void> exitApp() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('exitApp');
    } catch (e) {
      debugPrint('KioskService.exitApp echec: $e');
    }
  }

  /// Indique si la tablette est provisionnee "device owner" (kiosque
  /// complet) ou seulement en epinglage simple.
  Future<bool> isDeviceOwner() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isDeviceOwner') ?? false;
    } catch (e) {
      debugPrint('KioskService.isDeviceOwner echec: $e');
      return false;
    }
  }
}
