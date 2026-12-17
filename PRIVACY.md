# Politique de confidentialité — Fog

*Dernière mise à jour : 17 décembre 2026* · [English version below](#privacy-policy--fog)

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

## Hermes (messagerie)
Hermes fonctionne avec votre compte Telegram, votre boîte mail, ou les deux.

### Avec Telegram
- Hermes utilise **votre compte Telegram** (bibliothèque officielle TDLib).
  Votre numéro de téléphone, le code de connexion, vos conversations et vos
  messages sont échangés **directement entre votre téléphone et les serveurs
  de Telegram**, sans passer par le développeur. La
  [politique de confidentialité de Telegram](https://telegram.org/privacy)
  s'applique à ces données.
- Les données de session Telegram sont conservées dans l'espace privé de
  l'application sur votre téléphone.

### Avec votre boîte mail
- L'application se connecte **directement** aux serveurs de votre fournisseur
  de messagerie, par une connexion chiffrée, sans passer par le développeur.
  La politique de confidentialité de votre fournisseur s'applique.
- Votre adresse et votre mot de passe sont conservés dans le stockage sécurisé
  du téléphone et ne sont envoyés qu'à votre fournisseur.
- Avec **Gmail** sur Android, vous vous connectez sur l'écran de Google : Fog ne
  voit pas votre mot de passe. Google lui remet un accès temporaire à votre
  boîte mail et votre adresse. Cet accès sert uniquement à afficher et à envoyer
  vos messages dans Hermes. Se déconnecter le retire ; vous pouvez aussi le
  faire sur <https://myaccount.google.com/connections>.
- L'utilisation par Fog des informations reçues des API Google respecte la
  [politique de Google sur les données utilisateur](https://developers.google.com/terms/api-services-user-data-policy),
  y compris ses exigences d'utilisation limitée (*Limited Use*) : ces données ne
  sont ni vendues, ni transmises au développeur ou à des tiers, ni utilisées
  pour la publicité ou l'entraînement d'une IA.
- Pour trouver les messages de Fog, l'application lit les en-têtes
  (expéditeur, destinataire, date, identifiants) des 500 derniers emails reçus
  et envoyés. Elle ne lit le contenu que des emails envoyés avec Fog et de
  leurs réponses.
- **Les messages normaux sont des emails ordinaires, non chiffrés** : votre
  fournisseur et celui de votre contact peuvent les lire. Les emails de Fog
  portent un en-tête invisible qui permet de les reconnaître.

### Messages secrets et clés
- Les messages secrets sont cachés dans des images et protégés par une clé :
  Telegram ou votre fournisseur de messagerie ne voient que des images.
- Les clés des conversations sont conservées dans le stockage sécurisé du
  téléphone (Android Keystore / trousseau iOS) et ne sont jamais envoyées :
  elles s'échangent en face à face, par QR code ou mot de passe.

## Notifications
Quand un message arrive, Fog peut afficher une notification créée
par le téléphone lui-même (aucun serveur de notifications). Elle indique
seulement le nom de la conversation, jamais le contenu du message. Elles se
désactivent dans les paramètres de Fog ou du téléphone.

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
- Déconnexion de la boîte mail : même bouton. L'adresse, le mot de passe (ou l'accès Google) et les
  pièces jointes gardées sur le téléphone sont effacés ; les emails restent
  dans votre boîte.
- Les données détenues par Telegram se gèrent depuis Telegram, les emails
  depuis votre boîte mail.

## Sécurité
scrypt, XChaCha20 et HMAC pour les messages secrets, TLS pour les connexions. Les écrans sensibles sont protégés
contre les captures d'écran.

## Enfants
L'application ne s'adresse pas aux enfants de moins de 13 ans.

## Modifications et contact
Toute modification sera publiée sur cette page.
Contact :  theimax99@gmail.com

---

# Privacy policy — Fog

*Last updated: December 17, 2026*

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

## Hermes (messaging)
Hermes works with your Telegram account, your mailbox, or both.

### With Telegram
- Hermes uses **your Telegram account** (official TDLib library). Your phone
  number, the login code, your chats and messages travel **directly between
  your phone and Telegram's servers**, never through the developer.
  [Telegram's privacy policy](https://telegram.org/privacy) applies to them.
- The Telegram session data is kept in the app's private storage on your
  phone.

### With your mailbox
- The app connects **directly** to the servers of your email provider, over an
  encrypted connection, never through the developer. Your provider's privacy
  policy applies.
- Your address and password are kept in the phone's secure storage and are only
  sent to your provider.
- With **Gmail** on Android, you sign in on Google's own screen: Fog does not see
  your password. Google gives it a temporary access to your mailbox and your
  address. This access is only used to show and send your messages in Hermes.
  Logging out takes it back; you can also do so on
  <https://myaccount.google.com/connections>.
- Fog's use of information received from Google APIs adheres to the
  [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy),
  including the Limited Use requirements: this data is not sold, not passed on
  to the developer or third parties, and not used for advertising or to train
  AI.
- To find the messages of Fog, the app reads the headers (sender, recipient,
  date, identifiers) of the last 500 emails received and sent. It only reads
  the contents of the emails sent with Fog and of the replies to them.
- **Normal messages are ordinary emails, not encrypted**: your provider and
  your contact's can read them. The emails of Fog carry an invisible header
  that identifies them.

### Secret messages and keys
- Secret messages are hidden in images and protected by a key: Telegram or your
  email provider only see images.
- Chat keys are kept in the phone's secure storage (Android Keystore / iOS
  keychain) and are never sent: they are exchanged face to face, by QR code or
  password.

## Notifications
When a message arrives, Fog can show a notification created by the
phone itself (no notification server). It only shows the name of the chat,
never the content of the message. They can be turned off in Fog's settings or
the phone's.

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
- Disconnect the mailbox: same button. The address, the password (or Google access) and the
  attachments kept on the phone are erased; the emails stay in your mailbox.
- Data held by Telegram is managed from Telegram, emails from your mailbox.

## Security
scrypt, XChaCha20 and HMAC for the secret messages, TLS for the connections. Sensitive screens are protected against
screenshots.

## Children
The app is not directed at children under 13.

## Changes and contact
Any change will be published on this page.
Contact: theimax99@gmail.com
