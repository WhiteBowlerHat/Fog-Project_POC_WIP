# Politique de confidentialité — Fog

*Dernière mise à jour : 15 décembre 2026* · [English version below](#privacy-policy--fog)

Fog (« l'application ») est développée par Fog project. Cette page explique
quelles données l'application traite et où elles vont.

**En résumé : le développeur ne reçoit aucune donnée.** Fog n'a pas de
serveur, pas de compte Fog, pas de publicité ni de statistiques d'usage.

## Eole & Achlys (chiffrer / déchiffrer)
- Les fichiers et images que vous choisissez sont traités **uniquement sur
  votre téléphone**. Rien n'est envoyé sur Internet.
- Les mots de passe ne sont jamais enregistrés.
- Les images produites sont enregistrées là où vous le demandez, ou partagées
  avec l'application que vous choisissez.

## Hermes (messagerie via Telegram)
- Hermes utilise **votre compte Telegram** (bibliothèque officielle TDLib).
  Votre numéro de téléphone, le code de connexion, vos conversations et vos
  messages sont échangés **directement entre votre téléphone et les serveurs
  de Telegram**, sans passer par le développeur. La
  [politique de confidentialité de Telegram](https://telegram.org/privacy)
  s'applique à ces données.
- Les données de session Telegram sont conservées dans l'espace privé de
  l'application sur votre téléphone.
- Les clés des conversations sont conservées dans le stockage sécurisé du
  téléphone (Android Keystore / trousseau iOS) et ne sont jamais envoyées :
  elles s'échangent en face à face, par QR code ou mot de passe.
- Les messages secrets sont chiffrés avant l'envoi : Telegram ne voit qu'une
  image.

## Notifications
Quand un message Telegram arrive, Fog peut afficher une notification créée
par le téléphone lui-même (aucun serveur de notifications). Elle indique
seulement le nom de la conversation, jamais le contenu du message. Elles se
désactivent dans les paramètres de Fog ou du téléphone.
Sur Android, pour être averti même quand l'application est fermée, Telegram
envoie une notification « push » via Firebase Cloud Messaging (Google), comme
pour l'application Telegram officielle. Ce push est chiffré de bout en bout :
seul Fog, sur votre téléphone, peut le lire. Pour l'acheminer, Firebase
utilise un identifiant technique de l'installation de l'application.

## Caméra
La caméra sert uniquement à scanner le QR code d'une clé. L'analyse est faite
sur le téléphone (Google ML Kit, modèle intégré) ; les images ne sont ni
enregistrées ni envoyées. ML Kit peut transmettre à Google des informations
techniques anonymes de diagnostic et de performance.

## Photos et fichiers
L'application n'accède qu'aux images et fichiers que vous sélectionnez, ou
enregistre ceux que vous lui demandez d'enregistrer.

## Conservation et suppression
- Déconnexion de Telegram : bouton *Se déconnecter* dans Hermes (les clés des
  conversations sont conservées).
- Désinstaller l'application supprime ses données sur le téléphone (sur
  iPhone, le trousseau peut conserver les clés après la désinstallation).
- Les données détenues par Telegram se gèrent depuis Telegram.

## Sécurité
Chiffrement scrypt, XChaCha20 et HMAC. Les écrans sensibles sont protégés
contre les captures d'écran.

## Enfants
L'application ne s'adresse pas aux enfants de moins de 13 ans.

## Modifications et contact
Toute modification sera publiée sur cette page.
Contact :  theimax99@gmail.com

---

# Privacy policy — Fog

*Last updated: December 15, 2026*

Fog ("the app") is developed by Fog project. This page explains what data the
app handles and where it goes.

**In short: the developer receives no data.** Fog has no server, no Fog
account, no ads and no usage analytics.

## Eole & Achlys (encrypt / decrypt)
- The files and images you choose are processed **only on your phone**.
  Nothing is sent over the Internet.
- Passwords are never stored.
- The images produced are saved where you ask, or shared with the app you
  choose.

## Hermes (messaging through Telegram)
- Hermes uses **your Telegram account** (official TDLib library). Your phone
  number, the login code, your chats and messages travel **directly between
  your phone and Telegram's servers**, never through the developer.
  [Telegram's privacy policy](https://telegram.org/privacy) applies to them.
- The Telegram session data is kept in the app's private storage on your
  phone.
- Chat keys are kept in the phone's secure storage (Android Keystore / iOS
  keychain) and are never sent: they are exchanged face to face, by QR code or
  password.
- Secret messages are encrypted before sending: Telegram only sees a picture.

## Notifications
When a Telegram message arrives, Fog can show a notification created by the
phone itself (no notification server). It only shows the name of the chat,
never the content of the message. They can be turned off in Fog's settings or
the phone's.
On Android, to be notified even when the app is closed, Telegram sends a
"push" notification through Firebase Cloud Messaging (Google), as for the
official Telegram app. This push is end-to-end encrypted: only Fog, on your
phone, can read it. To deliver it, Firebase uses a technical identifier of the
app installation.

## Camera
The camera is only used to scan the QR code of a key. The analysis happens on
the phone (Google ML Kit, bundled model); the pictures are neither stored nor
sent. ML Kit may send anonymous technical diagnostic and performance
information to Google.

## Photos and files
The app only accesses the images and files you select, or saves those you ask
it to save.

## Retention and deletion
- Log out of Telegram: *Log out* button in Hermes (chat keys are kept).
- Uninstalling the app deletes its data on the phone (on iPhone, the keychain
  may keep the keys after uninstalling).
- Data held by Telegram is managed from Telegram.

## Security
scrypt, XChaCha20 and HMAC encryption. Sensitive screens are protected against
screenshots.

## Children
The app is not directed at children under 13.

## Changes and contact
Any change will be published on this page.
Contact: theimax99@gmail.com
