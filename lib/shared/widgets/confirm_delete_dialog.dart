import 'package:flutter/material.dart';

/// Boite de confirmation affichee avant toute suppression de donnees deja
/// saisies (ligne d'activite, ravitaillement, materiel, personnel...).
///
/// Retourne `true` seulement si l'utilisateur appuie explicitement sur le
/// bouton de suppression. Un retour arriere ou un appui hors de la boite
/// ferme le dialogue et renvoie `false`.
Future<bool> showDeleteConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Supprimer',
  String cancelLabel = 'Annuler',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(confirmLabel),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          ),
        ],
      );
    },
  );
  return confirmed == true;
}
