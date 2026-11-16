import 'package:aurora_drilling_report/shared/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Boite de dialogue admin du mode kiosque.
///
/// S'ouvre par un long appui discret sur le logo Aurora (ecran de connexion
/// ou menu principal). Demande le code PIN admin, puis propose :
/// - **Reprendre la main** : deverrouille le kiosque temporairement
///   (maintenance) ; l'application se re-verrouille toute seule des son
///   retour au premier plan.
/// - **Changer le code** : definit un nouveau code admin (hache, local).
/// - **Quitter l'application** : ferme l'application et rend la tablette
///   normale jusqu'a sa prochaine ouverture.
class AdminExitDialog extends ConsumerStatefulWidget {
  const AdminExitDialog({super.key});

  /// Ouvre la boite de dialogue admin (utilise par le long appui sur logo).
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AdminExitDialog(),
    );
  }

  @override
  ConsumerState<AdminExitDialog> createState() => _AdminExitDialogState();
}

class _AdminExitDialogState extends ConsumerState<AdminExitDialog> {
  static const _navy = Color(0xFF13233F);
  static const _orange = Color(0xFFF18E28);

  final _codeController = TextEditingController();
  final _newCodeController = TextEditingController();
  final _confirmCodeController = TextEditingController();

  bool _obscure = true;
  bool _unlocked = false;
  bool _wrongCode = false;
  bool _deviceOwner = false;
  String? _statusMessage;
  int _attemptsLeft = 5;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadDeviceInfo);
  }

  Future<void> _loadDeviceInfo() async {
    final owner = await ref.read(kioskServiceProvider).isDeviceOwner();
    if (!mounted) return;
    setState(() {
      _deviceOwner = owner;
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    _newCodeController.dispose();
    _confirmCodeController.dispose();
    super.dispose();
  }

  Future<void> _validateCode() async {
    final code = _codeController.text;
    if (code.isEmpty) {
      setState(() {
        _wrongCode = true;
      });
      return;
    }

    setState(() {
      _wrongCode = false;
    });

    final valid = await ref
        .read(adminCodeServiceProvider)
        .validate(code);

    if (!mounted) return;

    if (valid) {
      setState(() {
        _unlocked = true;
        _statusMessage = null;
      });
    } else {
      _attemptsLeft--;
      if (_attemptsLeft <= 0) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _wrongCode = true;
        _statusMessage =
            'Code incorrect. $_attemptsLeft essai${_attemptsLeft > 1 ? 's' : ''} restant${_attemptsLeft > 1 ? 's' : ''}.';
      });
    }
  }

  Future<void> _resumeControl() async {
    // Recupere le messenger avant la fermeture : apres le pop, le contexte
    // du dialogue n'est plus monte.
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(kioskServiceProvider).stopKiosk();
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Verrouillage suspendu. L\'application se re-verrouillera a son retour au premier plan.',
        ),
        backgroundColor: Color(0xFF0F9D8A),
      ),
    );
  }

  Future<void> _changeCode() async {
    final newCode = _newCodeController.text.trim();
    final confirm = _confirmCodeController.text.trim();

    if (newCode.length < 4) {
      setState(() {
        _statusMessage = 'Le nouveau code doit avoir au moins 4 chiffres/caracteres.';
      });
      return;
    }

    if (newCode != confirm) {
      setState(() {
        _statusMessage = 'Les deux codes ne correspondent pas.';
      });
      return;
    }

    try {
      await ref.read(adminCodeServiceProvider).changeCode(newCode);
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Code admin modifie avec succes.';
        _newCodeController.clear();
        _confirmCodeController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Erreur lors de l\'enregistrement du code.';
      });
    }
  }

  Future<void> _exitApp() async {
    await ref.read(kioskServiceProvider).exitApp();
    // exitApp ferme l'application cote natif ; rien a faire ici.
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // Contenu defilable : le clavier du champ code reduit fortement la
      // hauteur disponible, ce qui faisait deborder la colonne.
      scrollable: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      title: Row(
        children: [
          CircleAvatar(
            backgroundColor: _navy,
            child: const Icon(Icons.admin_panel_settings_rounded,
                color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          const Text(
            'Mode Admin',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
      content: _unlocked ? _buildUnlockedBody() : _buildLockedBody(),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _buildLockedBody() {
    return SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Entrez le code administrateur pour deverrouiller la tablette.',
            style: TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _codeController,
            obscureText: _obscure,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _validateCode(),
            decoration: InputDecoration(
              labelText: 'Code admin',
              prefixIcon: const Icon(Icons.pin_rounded),
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscure = !_obscure;
                  });
                },
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              errorText: _wrongCode ? 'Code incorrect' : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _statusMessage!,
              style: TextStyle(
                color: _wrongCode ? Colors.redAccent : _orange,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUnlockedBody() {
    return SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF8E1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF0E4BC)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded,
                    size: 18, color: _orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _deviceOwner
                        ? 'Kiosque complet actif (device owner).'
                        : 'Epinglage simple actif (tablette non provisionnee).',
                    style: const TextStyle(fontSize: 12.5, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _resumeControl,
            icon: const Icon(Icons.lock_open_rounded, size: 20),
            label: const Text('Suspendre le verrouillage (maintenance)'),
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              foregroundColor: _navy,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _exitApp,
            icon: const Icon(Icons.power_settings_new_rounded, size: 20),
            label: const Text('Quitter l\'application'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'CHANGER LE CODE ADMIN',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: Color(0xFF69758C),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _newCodeController,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Nouveau code (min. 4 caracteres)',
              prefixIcon: const Icon(Icons.pin_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _confirmCodeController,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Confirmer le nouveau code',
              prefixIcon: const Icon(Icons.pin_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _changeCode,
            icon: const Icon(Icons.key_rounded, size: 18),
            label: const Text('Enregistrer le nouveau code'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _navy,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _statusMessage!,
              style: TextStyle(
                color: _orange,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
