# TENGA KIBARE — Documentation déploiement & mode kiosque

> Guide complet pour l'application **Aurora Drilling Report** (TENGA KIBARE).
> À lire avant le premier déploiement d'une tablette sur le terrain.

---

## Sommaire

1. [Ce que fait le mode kiosque](#1-ce-que-fait-le-mode-kiosque)
2. [Compiler l'application (APK)](#2-compiler-lapplication-apk)
3. [Déployer sur une nouvelle tablette](#3-déployer-sur-une-nouvelle-tablette)
4. [L'accès admin (sortir du kiosque)](#4-laccès-admin-sortir-du-kiosque)
5. [Mettre à jour l'application sur le terrain](#5-mettre-à-jour-lapplication-sur-le-terrain)
6. [La signature (keystore) — TRÈS IMPORTANT](#6-la-signature-keystore--très-important)
7. [Désinstallation / réinstallation](#7-désinstallation--réinstallation)
8. [Problèmes fréquents](#8-problèmes-fréquents)
9. [Utilisation terrain — Ligne de temps](#9-utilisation-terrain--ligne-de-temps)
10. [Connexion hors-ligne (multi-comptes)](#10-connexion-hors-ligne-multi-comptes)
11. [Récapitulatif des informations sensibles](#11-récapitulatif-des-informations-sensibles)

---

## 1. Ce que fait le mode kiosque

Le mode kiosque **fige la tablette sur l'application** : les employés ne
peuvent rien ouvrir d'autre.

Deux niveaux, gérés automatiquement :

### Niveau 1 — Épinglage simple (par défaut, aucune configuration)

- Installé dès l'installation de l'APK, rien à faire.
- L'application se verrouille au premier plan ; barres système masquées ;
  écran reste allumé.
- **Limite :** un utilisateur malin peut sortir en maintenant
  « Récents + Retour » en même temps. L'application se re-verrouille dès
  qu'on y revient, mais la sortie reste possible.

### Niveau 2 — Kiosque complet (recommandé, nécessite un branchement USB une seule fois)

- Nécessite de déclarer une seule fois l'application **propriétaire de la
  tablette** (device owner) via USB — voir [section 3](#3-déployer-sur-une-nouvelle-tablette).
- Ensuite :
  - au **démarrage / redémarrage de la tablette**, c'est l'application qui
    s'ouvre automatiquement (elle devient l'écran d'accueil) ;
  - boutons **Accueil**, **Récents**, **notifications** : tous bloqués ;
  - **impossible d'ouvrir une autre application** ;
  - **impossible de désinstaller l'application** (bouton grisé dans les
    Paramètres) ;
  - la seule sortie est l'**option admin avec code PIN** (voir section 4).

Si l'application est désinstallée puis réinstallée sans re-provisionnement,
elle retombe toute seule en niveau 1 (épinglage simple) — tout continue de
fonctionner, seule la sortie « force » est plus faible.

---

## 2. Compiler l'application (APK)

Sur le PC de développement (Flutter installé) :

```bash
flutter pub get
flutter build apk --release
```

L'APK est produit dans :

```
build\app\outputs\flutter-apk\app-release.apk
```

C'est **ce fichier** qu'on envoie sur le terrain (WhatsApp, e-mail, clé USB…).

⚠️ **Avant chaque envoi, incrémenter la version** dans `pubspec.yaml`
(ex. `1.0.0+1` → `1.0.0+2`) : Android refuse d'installer un APK de version
inférieure ou égale à celui déjà installé.

---

## 3. Déployer sur une nouvelle tablette

### Étape A — Préparer la tablette

> Idéalement **tablette neuve ou réinitialisée**. Le mode kiosque complet
> exige qu'aucun compte (Google, etc.) ne soit configuré dessus.

1. Allumer la tablette, passer l'écran de configuration sans ajouter de compte.
2. **Paramètres → À propos de la tablette** → taper 7 fois sur « Numéro de
   build » → les Options développeur apparaissent.
3. **Paramètres → Options développeur** → activer **Débogage USB**.
4. Brancher la tablette en USB au PC → accepter la boîte
   « Autoriser le débogage USB » sur la tablette.

Vérifier que le PC voit la tablette :

```bash
adb devices
```

(doit afficher le numéro de série de la tablette, état `device`)

### Étape B — Installer l'APK

```bash
adb install -r app-release.apk
```

Ou simplement : copier l'APK sur la tablette et l'ouvrir depuis un gestionnaire
de fichiers → Installer.

### Étape C — Provisionner le kiosque complet (une seule fois)

```bash
adb shell dpm set-device-owner com.tenga.kibare/.KioskAdminReceiver
```

Réponse attendue :

```
Success: Device owner set to package com.tenga.kibare
```

> ⚠️ Cette commande échoue si des comptes sont configurés sur la tablette.
> Il faut alors les retirer (Paramètres → Comptes) ou réinitialiser la
> tablette.

### Étape D — Terminer

1. Débrancher le câble USB.
2. Désactiver les Options développeur (recommandé).
3. Redémarrer la tablette pour vérifier : **l'application s'ouvre toute seule**.

L'employé se connecte avec ses identifiants et travaille. Rien d'autre à faire.

---

## 4. L'accès admin (sortir du kiosque)

### Comment ouvrir l'option admin

**Appui long (environ 1 seconde) sur le logo Aurora** :

- sur l'**écran de connexion** (logo en haut), ou
- dans le **menu principal** après connexion (petit logo dans la barre du haut).

La boîte « Mode Admin » s'ouvre et demande le code.

### Le code admin

| | |
|---|---|
| **Code par défaut** | `123456` |
| **Modifiable ?** | Oui — depuis la boîte admin une fois déverrouillée |
| **Stockage** | Haché (SHA-256) dans un fichier local `admin_code.json` |

Après une désinstallation/réinstallation, le code personnalisé disparaît :
le code redevient **le code par défaut**.

### Les 3 options une fois le code validé

1. **Suspendre le verrouillage (maintenance)** — déverrouille la tablette
   temporairement sans fermer l'application. Dès qu'on revient dans
   l'application, elle se re-verrouille toute seule. Pratique pour brancher
   la tablette en USB, régler le Wi-Fi, etc.
2. **Quitter l'application** — ferme l'application et rend le launcher
   normal de la tablette. La tablette reste « normale » jusqu'à la prochaine
   ouverture de l'application (ou de son redémarrage).
3. **Changer le code admin** — définit un nouveau code PIN (minimum
   4 caractères).

Après **5 codes erronés**, la boîte se ferme (il faut rouvrir par un nouvel
appui long sur le logo).

---

## 5. Mettre à jour l'application sur le terrain

### La règle d'or

> **NE JAMAIS DÉSINSTALLER l'application pour la mettre à jour.**
> On installe le nouvel APK **par-dessus** l'ancien.

La personne sur le terrain (aucune compétence technique requise) :

1. Reçoit le nouvel APK (WhatsApp, e-mail, clé USB…).
2. L'ouvre → Android affiche « *Une mise à jour de cette application sera
   installée* » → elle appuie sur **Installer**.
3. Rouvre l'application. C'est tout.

**Ce qui est conservé :**
- ✅ le mode kiosque complet (device owner) — **pas besoin de rebrancher en USB** ;
- ✅ toutes les données locales (feuilles non synchronisées) ;
- ✅ la liaison entreprise, le code admin personnalisé, la session.

**Conditions** (normalement déjà remplies, voir section 6) :
- même clé de signature que l'APK déjà installé ;
- même identifiant d'application (`com.tenga.kibare`) ;
- numéro de version (`+N`) **strictement supérieur** à l'installé.

---

## 6. La signature (keystore) — TRÈS IMPORTANT

Toutes les mises à jour doivent être signées avec la **même clé** que
l'original. Sinon Android refuse l'installation par-dessus.

Le projet contient un keystore de production :

| | |
|---|---|
| **Fichier** | `tenga-release.keystore` (racine du projet) |
| **Alias** | `tenga-upload` |
| **Mot de passe store & key** | `TengaKibare2026!` |
| **Validité** | 30 ans (jusqu'en 2056) |
| **Empreinte (à conserver)** | à obtenir via la commande ci-dessous |

La configuration est dans `android/app/build.gradle.kts`. Les valeurs peuvent
être surchargées par variables d'environnement : `TENGA_KEYSTORE_PATH`,
`TENGA_KEY_ALIAS`, `TENGA_KEYSTORE_PASSWORD`, `TENGA_KEY_PASSWORD`.

### Sauvegarder l'empreinte (une fois)

```bash
keytool -list -v -keystore tenga-release.keystore -alias tenga-upload
```

Noter les lignes `SHA1` et `SHA256`.

### ⚠️ SI LE KEYSTORE EST PERDU

- **impossible** d'installer une mise à jour par-dessus l'existante ;
- il faudra désinstaller l'application sur chaque tablette (donc perte des
  données non synchronisées + re-provisionnement USB du kiosque complet).

**→ Faire immédiatement 2 copies de sauvegarde du fichier
`tenga-release.keystore` et de ses mots de passe** (clé USB sécurisée +
coffre/emplacement cloud privé). Le fichier est exclu de Git
(`*.keystore` dans `.gitignore`).

---

## 7. Désinstallation / réinstallation

À connaître, même si en mode kiosque complet la désinstallation est bloquée :

| Élément | Après réinstallation |
|---|---|
| Application en épinglage simple | ✅ fonctionne immédiatement |
| Relance auto au démarrage de la tablette | ✅ fonctionne (receiver BOOT) |
| Code admin personnalisé | ❌ perdu → code par défaut `123456` |
| Liaison entreprise / session / **données locales (feuilles non synchronisées)** | ❌ **perdus** — synchroniser avant ! |
| Kiosque complet (device owner) | ❌ perdu → refaire la commande de la section 3-Étape C |

> La désinstallation nécessite d'abord de sortir du kiosque via le code admin
> (option « Quitter l'application »), ou un reset d'usine de la tablette.

---

## 8. Problèmes fréquents

| Problème | Cause / Solution |
|---|---|
| `adb devices` ne montre rien | Activer le Débogage USB ; accepter la boîte sur la tablette ; changer de câble/port USB |
| `dpm set-device-owner` échoue (« accounts already exist » ou « not allowed ») | Des comptes sont configurés sur la tablette → les retirer (Paramètres → Comptes) ou réinitialiser la tablette |
| L'APK refuse de s'installer par-dessus (« App not installed ») | Version non incrémentée (`+N`) ou signature différente (keystore perdu/changé) |
| Un bandeau « Mode kiosque » / dialogue d'épinglage s'affiche au lancement | Normal en mode épinglage simple (tablette non provisionnée) — faire l'étape C de la section 3 pour le kiosque complet silencieux |
| L'application ne se re-verrouille pas après une sortie admin | Elle se re-verrouille au **retour au premier plan** de l'application — rouvrir l'application |
| Écran s'éteint | Non prévu : l'application maintient l'écran allumé (FLAG_KEEP_SCREEN_ON). Vérifier que la batterie n'est pas vide |
| « Aucune activité disponible » à l'ajout | Les tâches du projet ne sont pas (ou plus) dans la base locale → relancer la synchronisation / le bootstrap, puis réessayer |
| Une activité affiche « Activité introuvable » | La tâche Odoo liée n'est plus dans la base locale → ouvrir **Changer l'activité** pour la rattacher à une tâche valide |
| Un compte ne peut plus se connecter hors-ligne après qu'un autre compte s'est connecté avec internet | Ne doit plus arriver : les comptes sont enregistrés séparément (voir section 10) |
| En hors-ligne, les informations d'un autre compte s'affichent | L'identité est restaurée par compte ; pour un compte enregistré avant la mise à jour, faire une connexion avec internet une fois (voir section 10) |

---

## 9. Utilisation terrain — Ligne de temps

### Ajouter une activité en fin de shift

Toucher une tuile de catégorie (`Net Operating Hours`, `DOWN / ARRET`,
`DELAY / RETARD`, `STANDAY / ATTENTE`), puis choisir l'activité.

Un bouton **« Ajouter une activité »** est également affiché sous la dernière
activité : plus besoin de remonter jusqu'aux tuiles quand la ligne de temps est
longue.

Le choix de la catégorie (ajout, insertion ou changement d'activité) s'affiche
en **cartes** : horizontales sur grand écran, verticales sur petit écran.

### Hole No. — suggestion

Un seul trou est proposé à la fois dans le champ **Hole No.** : le trou le plus
récent de la feuille en cours, sinon le dernier trou enregistré du projet.

### Forage — correction d'un mettrage déjà saisi

Les passes de forage d'un même trou forment une chaîne : le `A` d'une passe est
le `De` de la suivante. Le `De` est donc rempli automatiquement et **protégé**
par défaut.

Pour le modifier quand même, toucher le champ `De` : un avertissement indique
que cela peut créer un écart ou un chevauchement dans la chaîne des passes.
Après confirmation (« Modifier quand même »), le champ devient saisissable pour
cette ouverture de l'éditeur ; « Annuler » le laisse verrouillé. L'accord est
redemandé à chaque réouverture.

Modifier une passe **antérieure** est autorisé, même si une passe plus profonde
existe déjà sur le même trou. Exemple :

| Avant | Après |
|---|---|
| trou x : `10 → 20` | trou x : `10 → 21` |
| trou x : `20 → 30` | trou x : `21 → 30` |

Le `De` des passes suivantes est réaligné automatiquement sur le nouveau `A`,
**leur `A` restant inchangé** : la profondeur finale atteinte n'est pas modifiée,
seule la longueur de la passe suivante s'ajuste. Un message « Mettrages des
activités suivantes ajustés » s'affiche.

Le `A` d'une passe ne peut pas dépasser celui de la passe suivante : le message
« A doit être strictement inférieur au mettrage de l'activité suivante (…) »
bloque la saisie plutôt que de créer des intervalles qui se chevauchent.
L'ancien blocage « De doit être supérieur ou égal à … » ne s'applique plus aux
passes antérieures : seul le mettrage réellement précédent est pris en compte.

### Heures — minuit et poste de nuit

Odoo attend une valeur numérique **24:00** pour la fin d'un poste qui se termine
à minuit. `00:00` serait interprété comme 0.0, donc inférieur à l'heure de début
du poste de nuit, et refusé à la synchronisation.

Dans le sélecteur, **minuit précis s'affiche `24:00`**. Immédiatement après,
l'affichage revient à une horloge normale : `00:01`, `00:05`, `00:10`… puis
`01:00`, etc. Le sélecteur d'un poste de nuit se termine donc par
`… 23:55, 24:00, 00:05, 00:10 …`.

L'affichage est une horloge, mais la valeur enregistrée garde le décalage du
poste : minuit = 24.0, `00:05` = 24.083, `08:00` du lendemain = 32.0. C'est
cette valeur décimale qui est envoyée à Odoo, pas le `0.083` brut de l'horloge.

La règle est identique pour les activités, le personnel et les
équipements/carburant. Une ancienne ligne enregistrée à `00:00` est
présélectionnée sur `24:00` dans le sélecteur.

### Insérer une activité oubliée entre deux activités

Dans **Ligne de temps**, un bouton **« Insérer une activité ici »** est affiché
au-dessus de chaque activité (et avant la première).

1. Toucher le bouton à l'endroit voulu.
2. Choisir la catégorie, puis l'activité.
3. L'éditeur s'ouvre avec :
   - **début** = fin de l'activité précédente (non modifiable) ;
   - **fin** = début de l'activité suivante (ou +15 min par défaut).
4. Choisir l'heure de fin réelle, puis valider.

Après validation, les activités suivantes sont **rechaînées** : leur heure de
début devient la fin de l'activité insérée, leur heure de fin reste inchangée.
Un message rappelle de vérifier les horaires suivants. Si une activité suivante
doit durer plus longtemps, ouvrir son bouton **Modifier** et corriger son heure
de fin : le chaînage se recalcule automatiquement.

### Modifier complètement une activité (y compris l'activité / le libellé)

Chaque carte de la ligne de temps propose deux actions :

- **Modifier** : horaires et champs (hole, mètres, commentaire…) ;
- **Changer l'activité** : choisit une autre catégorie et une autre tâche. La
  ligne garde sa position et ses horaires ; le code et le libellé sont
  remplacés. Les champs opérationnels (hole, De/A, mètres, distance) sont
  conservés si la catégorie ne change pas, sinon ils sont vidés.

> Le libellé n'est pas un texte libre : il provient de la tâche Odoo.
> « Changer le libellé » = choisir une autre tâche. La synchronisation envoie
> le code (`item`) et l'identifiant de tâche (`tacheOdooId`), pas un texte libre.

### Distance des activités MOVE (codes 50 et 51)

Pour les activités MOVE des codes **50** et **51**, le champ **Distance**
(mètres) reste affiché mais est **facultatif** : l'enregistrement n'est plus
bloqué s'il est vide. Les autres contrôles (horaires, Hole No., De/A) ne
changent pas.

### Si une tâche n'existe plus sur la tablette

L'édition s'ouvre quand même (tâche reconstruite depuis le code enregistré) au
lieu d'afficher « Tâche introuvable ». Utiliser **Changer l'activité** pour
rattacher la ligne à une tâche valide, ou relancer une synchronisation.

---

## 10. Connexion hors-ligne (multi-comptes)

**Règle** : la première connexion d'un compte exige internet. Ensuite, ce compte
peut se connecter sans réseau pendant **7 jours** après sa dernière connexion
en ligne.

Plusieurs comptes peuvent être enregistrés sur la même tablette : se connecter
avec un autre compte avec internet **n'efface pas** les comptes déjà enregistrés.
Chaque compte garde son propre mot de passe haché (salt + SHA-256), sa propre
date d'expiration **et sa propre identité** (nom, société, projets) : la connexion
de `y` ne prolonge pas les 7 jours de `x` et n'affiche pas les informations de `x`
quand on se connecte avec `y`.

- Les identifiants et l'identité sont stockés dans `offline_auth.json`
  (format v2, indexé par `(base, login)`). L'ancien format à un seul compte est
  migré automatiquement, sans perte du compte déjà enregistré.
- Lors d'une connexion hors-ligne, l'identité du compte saisi est remise dans le
  cache de portée avant l'ouverture du menu.
- **Comptes enregistrés avant cette mise à jour** : leur identité n'avait pas été
  sauvegardée. Ils doivent faire **une connexion avec internet** une seule fois
  pour l'enregistrer ; sinon le hors-ligne est refusé avec le message « Ce compte
  doit se connecter une fois avec internet pour enregistrer son identité ».
  Cela évite d'attribuer des saisies au mauvais utilisateur.
- Si un compte n'a jamais fait de connexion en ligne, le hors-ligne est refusé
  avec le message « Une première connexion avec internet est nécessaire ».
- **Changement de société** : par sécurité, tous les comptes enregistrés sont
  effacés ; chaque utilisateur devra refaire une connexion avec internet.

---

## 11. Récapitulatif des informations sensibles

À conserver précieusement (coffre, papier, cloud privé) :

```
Identifiant application : com.tenga.kibare
Code admin par défaut   : 123456
Keystore                : tenga-release.keystore (racine du projet)
Alias                   : tenga-upload
Mot de passe            : TengaKibare2026!
Commande provisionnement:
  adb shell dpm set-device-owner com.tenga.kibare/.KioskAdminReceiver
```

---

## Annexe technique — ce qui a été mis en place dans le code

| Fichier | Rôle |
|---|---|
| `android/app/src/main/kotlin/com/tenga/kibare/MainActivity.kt` | Canal `kiosk_channel` : verrouillage/déverrouillage (`startLockTask`/`stopLockTask`), statut device owner, sortie complète, mode immersif, écran toujours allumé, config device owner (lock task packages + launcher par défaut) |
| `android/app/src/main/kotlin/com/tenga/kibare/KioskAdminReceiver.kt` | Receiver d'administration requis pour le device owner |
| `android/app/src/main/kotlin/com/tenga/kibare/BootUpReceiver.kt` | Relance l'application au démarrage de la tablette |
| `android/app/src/main/res/xml/device_admin_policies.xml` | Politiques minimales du receiver d'administration |
| `android/app/src/main/AndroidManifest.xml` | Permissions `RECEIVE_BOOT_COMPLETED` + `WAKE_LOCK`, déclaration des receivers |
| `lib/shared/services/kiosk_service.dart` | Pont Dart ↔ natif (MethodChannel) |
| `lib/shared/services/admin_code_service.dart` | Code admin : validation, changement, stockage haché (`admin_code.json`) |
| `lib/app/kiosk_controller.dart` | Verrouille au lancement + re-verrouille à chaque retour au premier plan (WidgetsBindingObserver) |
| `lib/features/auth/presentation/admin_exit_dialog.dart` | Boîte admin : code PIN, suspendre, quitter, changer le code |
| `lib/features/auth/presentation/login_screen.dart` | Long appui sur logo → boîte admin |
| `lib/features/auth/presentation/post_login_menu_screen.dart` | Long appui sur logo → boîte admin |
| `android/app/build.gradle.kts` | `applicationId` = `com.tenga.kibare` + signature release |
