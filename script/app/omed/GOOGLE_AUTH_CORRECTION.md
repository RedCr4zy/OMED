# Corriger la connexion Google avec Google Cloud et Supabase

## Architecture actuelle

La connexion Google ne passe pas directement par Firebase. Google Cloud doit fournir :

1. un client OAuth Android ;
2. un client OAuth Web ;
3. le provider Google configure dans Supabase.

Supabase contient le projet `buoeidbmqzmuzfcxxiri`.

Valeurs actuelles du projet :

- application Android : `com.example.omed`
- projet Supabase : `buoeidbmqzmuzfcxxiri`
- URL Supabase : `https://buoeidbmqzmuzfcxxiri.supabase.co`
- ancien client Web Google dans le projet : `749606226377-sqhnm5pvvcrp5jnvrliitm5pvcih2e28.apps.googleusercontent.com`
- client Web actif dans `lib/.env.local` : `749606226377-nbtekkm8j9ebo6evpukskef29kel6dsi.apps.googleusercontent.com`

Le code Android utilise la valeur Web comme `serverClientId` pour obtenir un ID Token. Cette valeur doit donc etre le client OAuth Web, pas le client Android.

## 1. Renouveler les secrets exposes

Un secret Google precedent a ete expose dans des fichiers embarques par l'application.

Dans Google Cloud Console :

1. ouvrir **APIs & Services > Credentials** ;
2. ouvrir ou trouver le client OAuth Web actif ;
3. supprimer ou renouveler ce client secret ;
4. creer un nouveau client secret ;
5. utiliser ce nouveau secret uniquement dans la configuration Google du dashboard Supabase ;
6. ne plus conserver le secret dans `lib/.env.local`, `lib/secrets.dart`, le depot ou les builds.

Une application Flutter ne peut pas proteger un secret Google. Pour la connexion Google avec Supabase, la configuration doit etre faite dans Supabase et non dans l'application.

## 2. Creer les bons clients OAuth dans Google Cloud

### 2.1 Client OAuth Web

Dans Google Cloud Console :

1. ouvrir **APIs & Services > OAuth consent screen** ;
2. configurer le nom de l'application ;
3. selectionner les utilisateurs testes si l'application est en mode Test ;
4. ajouter les scopes `openid`, `email` et `profile` ;
5. ouvrir **APIs & Services > Credentials** ;
6. creer des identifiants **OAuth client ID** ;
7. choisir **Application type: Web application** ;
8. conserver le Client ID genere ;
9. conserver le Client Secret genere ;
10. ne pas ajouter ici `omed://login-callback/`.

Pour Supabase, Google Cloud ne doit recevoir qu'une seule URI autorisee de redirection Google :

```text
https://buoeidbmqzmuzfcxxiri.supabase.co/auth/v1/callback
```

Cette URL est renseignee dans **Authorized redirect URIs** du client OAuth Web.

Ne pas remplacer cette URL par une URI `omed://...`. La redirection de Google vers Supabase est geree par Supabase, puis Supabase renvoie vers l'application.

### 2.2 Client OAuth Android

Dans Google Cloud Console :

1. ouvrir **APIs & Services > Credentials** ;
2. creer des identifiants **OAuth client ID** ;
3. choisir **Application type: Android** ;
4. saisir :

```text
Nom : OMED Android
Package name : com.example.omed
SHA-1 : empreinte du certificat utilise pour signer le build
```

Pour obtenir les empreintes du certificat debug :

```sh
keytool -list -v \
  -keystore ~/.android/debug.keystore \
  -alias androiddebugkey \
  -storepass android \
  -keypass android
```

Copier uniquement la valeur **SHA1** dans Google Cloud.

Si Android Studio ou Gradle utilise deja un keystore debug different, lancer aussi :

```sh
cd script/app/omed/android
./gradlew signingReport
```

Dans l'environnement actuel, cette commande est bloquee tant que `android/local.properties` contient un ancien chemin Windows pour le SDK Flutter. Corriger d'abord cette valeur locale :

```properties
flutter.sdk=/chemin/local/vers/flutter
sdk.dir=/chemin/local/vers/Android/Sdk
```

Pour un build release, creer la cle privée de signature et renseigner ses proprietes Gradle dans `~/.gradle/gradle.properties` :

```properties
OMED_RELEASE_STORE_FILE=/chemin/prive/omed-release.jks
OMED_RELEASE_STORE_PASSWORD=mot-de-passe-keystore
OMED_RELEASE_KEY_ALIAS=omed
OMED_RELEASE_KEY_PASSWORD=mot-de-passe-cle
```

Ensuite, ajouter a Google Cloud le SHA-1 du certificat release avec :

```sh
keytool -list -v -keystore /chemin/prive/omed-release.jks -alias omed
```

Chaque certificat utilise pour distribuer ou lancer l'application doit avoir son SHA-1 dans le client Android.

## 3. Configurer Supabase

Dans Supabase Dashboard :

1. ouvrir **Authentication > Sign In / Providers** ;
2. activer **Google** ;
3. utiliser le nouveau **Client ID Web** Google ;
4. utiliser le nouveau **Client Secret Web** Google ;
5. enregistrer.

Dans **Authentication > URL Configuration** :

- Site URL : l'URL publique ou locale de l'application ;
- Redirect URLs : ajouter temporairement ou definitivement :

```text
omed://login-callback/
```

Pour l'application desktop, Supabase doit etre autorise a rediriger vers ce scheme. Pour Android, l'echange natif utilise l'ID Token et n'utilise pas directement `omed://login-callback/`.

## 4. Corriger les identifiants de l'application

Dans `lib/.env.local`, conserver uniquement les valeurs publiques necessaires :

```dotenv
supabaseUrl=https://buoeidbmqzmuzfcxxiri.supabase.co
supabasePublishableKey=<votre-cle-publiable-Supabase>
googleClientId=<Client-ID-OAuth-Web>
googleClientSecret=<supprimer-cette-ligne>
```

La suppression de `googleClientSecret` est obligatoire.

Apres la creation des nouveaux clients OAuth, supprimer l'ancien client dans Google Cloud ou verifier qu'il n'est plus utilise.

Les fichiers suivants ne doivent pas avoir des valeurs differentes :

- `lib/.env.local`
- `lib/secrets.dart`
- `android/app/src/main/res/values/strings.xml`

Pour Android, `googleClientId` dans l'application doit etre le **Client ID Web**, pas le Client ID Android.

Le Client ID Android est cree uniquement dans Google Cloud Console pour enregistrer le package et les empreintes SHA-1.

Le fichier `android/app/google-services.json` n'est pas necessaire pour une authentification Google implementee par `google_sign_in`. Il peut contenir des informations Firebase et doit etre retire si aucune fonctionnalite Firebase n'est utilisee.

Le plugin Gradle Google Services doit egalement etre retire si il n'y a aucun usage Firebase :

```kotlin
// android/settings.gradle.kts
// Retirer com.google.gms.google-services

// android/app/build.gradle.kts
plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}
```

Cela ne change pas la validite du client OAuth Android, qui reste gere dans Google Cloud Console.

## 5. Android : verification exacte

Le code Android doit appeler Google avec le Client ID Web :

```dart
final credentials = await _googleSignIn.signInOnline();
```

Dans `AuthService`, `_googleSignIn` doit etre initialise avec :

```dart
GoogleSignIn(
  params: GoogleSignInParams(
    clientId: dotenv.env['googleClientId'],
  ),
);
```

Ne pas passer de `googleClientSecret` sur Android.

Puis l'ID Token recu doit etre envoye a Supabase :

```dart
await Supabase.instance.client.auth.signInWithIdToken(
  provider: OAuthProvider.google,
  idToken: credentials.idToken!,
  accessToken: credentials.accessToken,
);
```

Installer l'application avec un build debug ou release :

```sh
cd script/app/omed
flutter clean
flutter pub get
flutter run -d android
```

La version installee doit correspondre exactement au package `com.example.omed` et etre signee par un certificat dont le SHA-1 a ete ajoute dans Google Cloud.

## 6. Codes d'erreur Android courants

### `DEVELOPER_ERROR`

Causes probables :

- SHA-1 absent ou incorrect ;
- package name different de `com.example.omed` ;
- certificat debug/release different de celui enregistre ;
- ancien build installe avec une ancienne signature ;
- client Android OAuth introuvable.

Verifier avec :

```sh
cd script/app/omed/android
./gradlew signingReport
adb logcat | grep -i google
```

Desinstaller puis reinstaller l'application avant chaque test de signature.

### `Google n'a retourne aucun ID Token`

Causes probables :

- `clientId` utilise dans Dart correspond au client Android au lieu du client Web ;
- le Client ID Web n'est pas configure dans Supabase ;
- le provider Google est desactive dans Supabase ;
- un ancien client Web est encore utilise.

### `ApiException: 10`

Cette erreur correspond generalement a une configuration Android OAuth invalide : SHA-1, package ou certificat.

### `sign_in_failed`

Verifier que le client OAuth Android utilise exactement :

- package : `com.example.omed`
- SHA-1 : empreinte du certificat de ce build

## 7. Linux : corriger le retour OAuth

Le code actuel appelle Supabase avec :

```dart
redirectTo: 'omed://login-callback/'
```

La cible Linux doit etre capable de recevoir ce lien.

L'application Linux doit enregistrer le scheme et faire un appel au demarrage pour recuperer le lien initial. Cette implantation n'existe pas actuellement. Elle necessite au minimum :

```dart
final initialLink = await _appLinks.getInitialLink();
```

suivi du traitement avec :

```dart
await Supabase.instance.client.auth.getSessionFromUrl(initialLink);
```

Le projet Linux doit egalement rester avec :

```text
APPLICATION_ID = com.example.omed
G_APPLICATION_HANDLES_OPEN
G_APPLICATION_HANDLES_COMMAND_LINE
```

Puis installer un gestionnaire desktop pour `omed://`. Le fichier `.desktop` ou le paquet distribue doit declarer le scheme avec une entitee de type URI, et le handler doit relancer ou ouvrir l'application existante.

## 8. Windows : corriger le retour OAuth

Windows ne traite actuellement aucun `omed://` dans le code natif.

Il faut enregistrer une application URI dans le registre Windows ou, pour une application MSIX, declarer le protocole dans le manifeste du package.

Au minimum, enregistrer :

```text
omed://
```

vers l'executable OMED.

Le demarrage de l'application doit ensuite lire la ligne de commande ou appeler `AppLinks.getInitialLink()`, puis envoyer l'URI a `getSessionFromUrl()`.

## 9. macOS : corriger le retour OAuth

`macos/Runner/Info.plist` declare deja le scheme `omed` dans
`CFBundleURLTypes`. Il reste a verifier que le lien est bien transmis au
gestionnaire OAuth de l'application lors d'une ouverture a froid comme lors
d'une ouverture alors que l'application est deja lancee.

Si le retour OAuth n'est pas traite, completer la reception native dans
`AppDelegate` ou via `app_links`, puis verifier que le code PKCE est echange une
seule fois par Supabase.

L'ouverture du navigateur seule ne prouve pas que la session Supabase a ete
retablie : verifier le retour dans l'application et l'evenement d'authentification.

## 10. Points a corriger dans le code actuel

### A. Android

- remplacer tous les anciens Client ID par le nouveau Client ID Web ;
- supprimer `googleClientSecret` ;
- creer puis enregistrer le SHA-1 dans le client Android Google Cloud ;
- utiliser `signInOnline()` avec le Client ID Web ;
- ajouter un enregistrement du provider Google dans Supabase ;
- conserver `signInWithIdToken()`.

### B. Desktop

- enregistrer `omed://login-callback/` comme redirect URI Supabase ;
- enregistrer le scheme et son gestionnaire dans Linux et Windows ; le scheme
  macOS est deja declare, mais son traitement doit etre valide ;
- traiter le lien au demarrage avec `getInitialLink()` ;
- traiter les liens suivants avec `uriLinkStream` ;
- appeler `getSessionFromUrl()` pour echanger le code PKCE ;
- ne pas attendre que `signInWithOAuth()` retourne directement une session sur desktop.

### C. Configuration locale

- supprimer le secret Google de `lib/.env.local` ;
- supprimer la ligne du secret dans `lib/secrets.dart` ;
- supprimer les anciens clients Google ;
- ne pas utiliser Firebase tant qu'aucun SDK Firebase n'est necessaire.

## 11. Verification finale

### Android

1. executer `flutter clean` ;
2. desinstaller l'application ;
3. executer `flutter run -d android` ;
4. appuyer sur **Continuer avec google** ;
5. selectionner un compte ;
6. verifier que la session Supabase est creee ;
7. verifier dans Supabase Dashboard > Authentication > Users qu'un nouvel utilisateur apparait ;
8. verifier qu'aucune erreur `DEVELOPER_ERROR`, `ApiException: 10` ou `sign_in_failed` n'apparait.

### Linux

1. lancer l'application ;
2. appuyer sur Google ;
3. terminer la connexion dans le navigateur ;
4. verifier que le navigateur redirige vers `omed://login-callback/` ;
5. verifier que l'application reçoit le parametre `code` ;
6. verifier que `getSessionFromUrl()` crée une session ;
7. verifier que l'accueil s'affiche.

### Windows et macOS

Reproduire exactement le test Linux apres enregistrement du scheme URI :

1. navigateur ;
2. Google ;
3. retour Supabase ;
4. redirection vers `omed://login-callback/` ;
5. ouverture de l'application ;
6. echange PKCE ;
7. creation de la session Supabase.
