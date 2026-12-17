// English / French texts of the mobile app (same wording as the PC version,
// gui/i18n.py, adapted to a phone).

const languages = {'fr': 'Français', 'en': 'English'};

const _en = {
  // Mail
  'mail': 'Mail',
  'mail_error': 'Mail: {error}',
  'mail_login_title': 'Connect your mailbox',
  'mail_login_text': 'Fog uses your own email address: your conversations are sorted by sender. Only the emails '
      'sent with Fog, and the replies to them, are shown here. They stay in your mailbox.',
  'mail_not_encrypted': 'Normal messages are ordinary emails, not encrypted: the email providers can read them. '
      'Turn on Secret mode (the lock) to hide a message in images, protected by a key.',
  'mail_clear_notice': 'Ordinary email: not encrypted. Turn on the lock to hide it.',
  'mail_sender_not_checked': 'Your provider does not tell Fog whether the senders are genuine.',
  'mail_sender_failed': 'Your provider says this sender is probably forged.',
  'mail_sender_unknown': 'Sender not confirmed',
  'mail_address': 'Your email address',
  'mail_password': 'Password of your mailbox',
  'mail_app_password': 'App password',
  'mail_name': 'Your name (optional)',
  'mail_name_hint': 'Shown to the people you write to',
  'mail_sign_in': 'Connect',
  'mail_google': 'Sign in with Google',
  'mail_or_other': 'or with another address',
  'mail_use_google': 'For a Gmail address, sign in with Google: no password to type in Fog.',
  'mail_google_reconnect': 'Sign in with Google again',
  'mail_google_again': 'Google asks you to sign in again to keep reading your emails.',
  'mail_google_refused': 'Google does not give Fog access to this mailbox. Sign in again and accept the access to Gmail.',
  'mail_google_cancelled': 'Sign-in with Google cancelled.',
  'mail_google_other': 'Choose the account {address}. To use another one, log out first.',
  'mail_google_error': 'Google sign-in did not work: {error}',
  'mail_open_passwords': 'Create an app password',
  'mail_help_gmail': 'Gmail does not accept your usual password here. Create an "app password" (16 letters) for Fog: '
      'your Google account must have 2-Step Verification turned on.',
  'mail_help_icloud': 'Apple does not accept your usual password here. Create an "app-specific password" for Fog on '
      'account.apple.com > Sign-In and Security.',
  'mail_help_yahoo': 'Yahoo does not accept your usual password here. Create an "app password" for Fog in the '
      'security page of your account.',
  'mail_help_orange': 'If Orange refuses: allow mail apps in the settings of your mailbox on orange.fr.',
  'mail_help_gmx': 'First allow access by POP3 and IMAP in the settings of your mailbox on the GMX site.',
  'mail_provider_refused': '{provider} does not let other apps sign in with a password: Fog cannot use this address yet. '
      'Use another address.',
  'mail_servers_text': 'Fog does not know this provider. Check the names of the servers on its site (the connection '
      'is always encrypted).',
  'mail_imap': 'Incoming server (IMAP)',
  'mail_smtp': 'Outgoing server (SMTP)',
  'mail_bad_address': 'This email address is not valid.',
  'mail_no_password': 'Type the password.',
  'mail_bad_server': 'Type both servers, e.g. imap.example.com and smtp.example.com.',
  'mail_bad_login': 'The provider refused the address or the password.',
  'mail_no_network': 'The mail server does not answer. Check your connection.',
  'mail_tls': 'No secure connection with the mail server: nothing was sent.',
  'mail_signed_out': 'Not connected to your mailbox.',
  'mail_too_big': 'Too big for an email: {max} MB at most per file.',
  'mail_file_missing': 'This file is no longer in the mailbox.',
  'mail_logout': 'Disconnect the mailbox',
  'mail_logout_question': 'Disconnect this mailbox from Fog? Your sign-in is erased from this phone. The emails stay in '
      'your mailbox, and the keys of the chats are kept.',
  'mail_new_chat': 'New conversation',
  'mail_their_address': 'Email address of your contact',
  'mail_their_name': 'Name (optional)',
  'mail_new_chat_text': 'A contact without Fog gets an ordinary email, and their reply appears here. Fog is needed to '
      'read a secret message.',
  'mail_no_chats': 'No conversation yet. Start one with the button above.',
  'covers_resized': 'Big images were made smaller, to fit in an email.',
  // Telegram messaging
  'messages': 'Messages',
  'tg_setup_title': 'Telegram messaging',
  'tg_setup_text': 'This build of Fog has no Telegram API identifiers built in (developer '
      'build). Create them once on my.telegram.org > "API development tools" and enter them '
      'below, or build Fog with telegram_api.json so that users only sign in.',
  'api_id': 'api_id',
  'api_hash': 'api_hash',
  'save': 'Save',
  'next': 'Next',
  'tg_starting': 'Connecting to Telegram...',
  'tg_phone': 'Phone number, with the country code (e.g. +33 6 12 34 56 78)',
  'tg_code': 'Code received in Telegram or by SMS',
  'tg_code_sent': 'Code sent for {phone}',
  'tg_password': 'Two-step verification password',
  'tg_hint': 'Hint: {hint}',
  'tg_unsupported': 'This sign-in step is not handled by Fog (email, registration...). Sign in once '
      'with the official Telegram app, then try again.',
  'tg_logout': 'Log out of Telegram',
  'tg_logout_question': 'Log out of Telegram on this phone? The keys of the chats are kept.',
  'tg_forget': 'Forget the API identifiers',
  'tg_connected': 'Telegram connected',
  'tg_error': 'Telegram: {error}',
  'retry': 'Retry',
  'search': 'Search',
  'no_chats': 'No chat.',
  'chat_key': 'Fog key of this chat',
  'set_key': 'Set the key',
  'change_key': 'Change the key',
  'key_needed': 'Set the Fog key shared with this contact (the same on both phones, given outside '
      'this chat) to read and send messages.',
  'key_saved': 'Key saved.',
  'no_fog_messages': 'No Fog message in this chat yet.',
  'no_messages': 'No message in this chat yet.',
  'show_deleted': 'Show the deleted accounts ({n})',
  'deleted_account': 'Deleted account · read only',
  'read_only_deleted': 'This account was deleted: read only, you can no longer reply.',
  'last_you': 'You: ',
  'last_photo': 'Photo',
  'last_file': 'File',
  'last_message': 'Message',
  'notif_one': 'New message',
  'notif_many': '{n} new messages',
  'notif_channel': 'Hermes messages',
  'notifications': 'Notifications',
  'notifications_hint': 'A notification when a message arrives (Telegram or email): the name of the chat, never the content.',
  'coffee_question': 'Enjoy the app?',
  'coffee_link': 'Buy me a coffee',
  'password_empty': 'Type a password, or generate one.',
  'password_insecure': 'This password is not secure: someone who gets the images could guess it. Prefer '
      '12 characters or more, of different kinds (lower and upper case, digits, symbols), or generate one. '
      'You can still use it.',
  'password_insecure_current': 'This password is not secure: someone who gets the images could guess it. '
      'Change the key for a generated password or a QR code.',
  'no_key_title': 'No key',
  'no_key_question': 'The chat with {chat} has no Fog key yet: secret messages can be neither read nor '
      'sent. Set a key now?',
  'later': 'Later',
  'key_choose': 'Choose how you and your contact agree on the key. Do it in person, or by a call: never '
      'in this chat. Whoever has the key can read the secrets.',
  'key_mode_qr': 'QR code',
  'key_mode_qr_text': 'Fog creates a random 256-bit key (impossible to guess) and shows it as a QR code; '
      'your contact scans it with Fog. Best done face to face.',
  'recommended': 'Recommended',
  'create_qr': 'Create a QR code',
  'scan_qr': 'Scan a QR code',
  'key_mode_password': 'Password',
  'key_mode_password_text': 'A password you both know: typed by you, or generated by Fog (16 characters) '
      'and given to your contact.',
  'key_mode_password_button': 'Password',
  'key_mode_qr_current': 'Current key: QR code (random, 256 bits)',
  'key_mode_password_current': 'Current key: password',
  'fingerprint': 'Fingerprint',
  'fingerprint_hint': 'Compare it with the one on your contact\'s phone: the same fingerprint means the '
      'same key. It does not reveal the key.',
  'show_qr_again': 'Show the QR code again',
  'show_password_again': 'Show the password again',
  'remove_key': 'Remove the key',
  'remove_key_question': 'Remove the key of this chat from this phone? The secrets of this chat can no '
      'longer be read or sent until a key is set again.',
  'change_key_question': 'Change the key? Your contact must set the same new key. Secrets sent with the '
      'old key can no longer be read.',
  'reveal_title': 'Show the key',
  'reveal_question': 'Make sure nobody can see your screen. Show the key?',
  'show': 'Show',
  'qr_key_title': 'Key QR code',
  'qr_show_new': 'Your contact opens this chat in Fog, then Key > Scan a QR code, and scans this code. '
      'Then save the key on both phones and compare the fingerprints.',
  'qr_show_again': 'The key of this chat. Your contact can scan it again (Key > Scan a QR code).',
  'save_key': 'Save the key',
  'qr_received': 'Key received',
  'qr_received_text': 'Fingerprint: {fp}\n\nCheck that your contact\'s phone shows the same fingerprint, '
      'then save the key.',
  'camera_title': 'Camera',
  'camera_why': 'Fog needs the camera to scan the QR code of the key. Images are not saved nor sent: '
      'only the code is read, on the phone.',
  'camera_denied': 'Camera refused. Without it, use the Password mode.',
  'camera_blocked': 'The camera is blocked for Fog. Allow it in the settings of the phone (Apps > Fog > '
      'Permissions), or use the Password mode.',
  'allow_camera': 'Allow the camera',
  'open_settings': 'Open the settings',
  'camera_error': 'The camera cannot start ({error}).',
  'scan_hint': 'Aim at the QR code shown on your contact\'s phone.',
  'qr_not_fog': 'This QR code is not a Fog key.',
  'password': 'Password',
  'password_page_text': 'Generate a secure password of 16 random characters, or type one you agreed on '
      'with your contact. Give it outside this chat (in person, aloud).',
  'generate_password': 'Generate a password',
  'password_share_hint': 'Give it to your contact outside this chat.',
  'password_own': 'Password',
  'strength_0': 'Very weak · not secure',
  'strength_1': 'Weak · not secure',
  'strength_2': 'Fair · not secure',
  'strength_3': 'Good',
  'strength_4': 'Strong',
  'copied_cleared': 'Copied. The clipboard is emptied in 1 minute.',
  'decrypt_window': 'Hermes: automatic decryption',
  'decrypt_window_hint': 'Fog looks for secrets by itself in the images of this period only. Older '
      'images are searched only when you ask (button under the image).',
  'window_1': 'Last hour',
  'window_6': 'Last 6 hours',
  'window_24': 'Last 24 hours',
  'window_72': 'Last 3 days',
  'window_168': 'Last week',
  'search_secret': 'Look for a secret message',
  'secret_large': 'Big secret message: {n} image(s) · {size}',
  'decrypt_large': 'Decrypt',
  'large_title': 'Big secret message',
  'large_question': 'This secret is spread over {n} image(s): {size} to download. Decrypting it uses '
      'mobile data and a lot of memory; the app may slow down, or close on a phone with little memory. '
      'Decrypt anyway?',
  'secret_large_toast': 'Big secret message received',
  'secret_large_from': 'Big secret message received · {chat}',
  'menu_crypto': 'Encrypt · Decrypt',
  'menu_hermes': 'Messages: Telegram or email',
  'logout_short': 'Log out',
  'choose_images': 'Choose images',
  'add_images': 'Add images',
  'hide_file': 'Hide files in images',
  'hidden_content': 'Hidden: {what}',
  'secret_part': 'Part of the secret message below',
  'tg_login_title': 'Connect your Telegram account',
  'tg_authorize_text': 'Fog connects to your account like the Telegram app on a new device: enter '
      'your number and Telegram sends you a code (in the Telegram app, or by SMS). Fog then shows '
      'in Telegram > Settings > Devices, where you can remove its access at any time.',
  'in_images': 'in {n} images',
  'attach': 'Send images or files',
  'carriers_info': '{n} image(s) · capacity {cap} / needed {need}',
  'kind_video': 'Video',
  'kind_gif': 'GIF',
  'kind_voice': 'Voice message',
  'kind_sticker': 'Sticker',
  'kind_other': 'Message not shown by Fog',
  'checking': 'Looking for a hidden message...',
  'secret_received': 'Secret message received',
  'secret_sent': 'Secret message sent',
  'secret_received_toast': 'Secret message received',
  'secret_received_from': 'Secret message received · {chat}',
  'open': 'Open',
  'tap_to_show': 'Tap to show',
  'secret_wrong_key': 'Fog image: unreadable with the key of this chat (or images still missing)',
  'secret_no_key': 'Fog image: set the key of this chat to read it',
  'secret_on': 'Secret message (hidden in images)',
  'secret_off': 'Back to clear messages',
  'secret_mode': 'Secret mode: the message, or files (paperclip), will be hidden in images.',
  'secret_hint': 'Hidden message',
  'secret_title': 'Send a secret message',
  'secret_explain': 'The secret is spread over these images, sent as files (never '
      'recompressed). Your contact sees ordinary pictures; Fog finds the secret with the key of '
      'the chat. Add images for a big file.',
  'visible_caption': 'Visible caption (optional)',
  'visible_caption_hint': 'Seen by everyone, e.g. "Look at this view"',
  'send_secret': 'Hide and send',
  'image_unreadable': 'This image cannot be read.',
  'write_message': 'Message',
  'send': 'Send',
  'sending': 'Hiding and sending...',
  'fog_message': 'Fog message',
  'tap_to_read': 'Tap to read',
  'reading': 'Reading...',
  'wrong_key': 'Cannot be read with this key',
  'hidden_file': 'Hidden file: {name} ({size})',
  'err_bad_container': 'Not a valid .fog file.',
  'tagline': 'A thick fog dispelled by a light wind',
  'encrypt': 'Encrypt',
  'decrypt': 'Decrypt',
  'key': 'Key',
  'confirm_key': 'Confirm key',
  'show_key': 'Show key',
  'hide_key': 'Hide key',
  'nonce_in_metadata': 'Nonce in the metadata',
  'non_native': 'Non-native images',
  'non_native_tip': 'On: images in the formats enabled in Settings > Image conversion '
      '({formats}) can be added. They are converted to PNG during the encryption; the '
      'original files are not modified.',
  'no_format': 'no format enabled',
  'yes': 'Yes',
  'no': 'No',
  'file_to_hide': 'File to hide',
  'choose': 'Choose',
  'none': 'None',
  'input_images': 'Input images',
  'add': 'Add',
  'no_sources': 'No image selected.',
  'capacity_short': '{size} · {n} img',
  'images_short': '{n} img · {size}',
  'fits_short': '✓ OK',
  'fits': 'The message can be sent: it needs {need}, the images can hold {cap}.',
  'missing': 'Not enough room: {missing} missing (the message needs {need}, the images can hold '
      '{cap}). Add more images.',
  'nonce': 'Nonce',
  'nonce_optional': 'optional (read from the images if empty)',
  'sources_title': 'Input images',
  'sources_summary': 'Images: {images} · Size: {size}',
  'sources_summary_cap': 'Images: {images} · Size: {size} · Capacity: {capacity}',
  'remove': 'Remove',
  'remove_all': 'Remove all',
  'remove_all_question': 'Remove all the input images from the list?',
  'close': 'Close',
  'ok': 'OK',
  'cancel': 'Cancel',
  'cancelling': 'Cancelling...',
  'large_marker': '⚠ very large',
  'large_images_warning': 'Warning: these images are very large. They were added, but the '
      'encryption will need a lot of memory (at least {mem}) and can be slow:\n\n{list}',
  'images_refused': 'These images cannot be used and were not added:\n\n{list}',
  'reason_unreadable': 'unreadable, or not a real image',
  'reason_format': 'format not accepted (enable "Non-native images" and the format in Settings '
      '> Image conversion)',
  'reason_not_png': 'not a PNG image (a messaging app may have converted it)',
  'enter_key': 'Please enter a key.',
  'keys_mismatch': 'The two keys do not match.',
  'missing_file': 'Please choose the file to hide.',
  'missing_images': 'Please add at least one input image.',
  'progress_encrypt': 'Encryption in progress',
  'progress_decrypt': 'Decryption in progress',
  'stage_load': 'Loading the images...',
  'stage_prepare': 'Preparing (image order, keys)...',
  'stage_embed': 'Hiding the file in the images...',
  'stage_save': 'Writing the images...',
  'stage_read': 'Reading the hidden file...',
  'stage_write': 'Writing the recovered file...',
  'no_cancel_while_saving': 'Writing has started: it can no longer be cancelled.',
  'encrypt_cancelled': 'Encryption cancelled. No image was written.',
  'decrypt_cancelled': 'Decryption cancelled. No file was written.',
  'done': 'Done. {n} images are ready.',
  'done_nonce': 'Done. The nonce is NOT stored in the images. Keep it: without it the file '
      'cannot be recovered.',
  'send_hint': 'Send all the images to the receiver as files (not as photos: messaging apps '
      'convert photos and the hidden data is lost), and give them the key through another '
      'channel.',
  'share_images': 'Share the images',
  'save_images': 'Save the images',
  'saved_n': '{n} images saved.',
  'saved_downloads': '{n} images saved in Download › {folder}',
  'saved_ios': '{n} images saved in Files › On My iPhone › {folder}',
  'saved_to': '{n} images saved in {folder}',
  'save_failed': 'The images could not be saved:\n{error}',
  'copy': 'Copy',
  'copied': 'Copied',
  'recovered': 'File recovered: {name} ({size})',
  'save_file': 'Save the file',
  'share_file': 'Share the file',
  'saved': 'Saved.',
  'settings': 'Settings',
  'language': 'Language',
  'conversion': 'Image conversion',
  'conversion_hint': 'Formats converted to PNG when "Non-native images" is on (Encrypt panel).',
  'help': 'Help',
  'how_to': 'How it works',
  'about': 'About',
  'about_text': 'Fog Project hides any file inside a set of PNG images, at secret positions that '
      'depend on a key. It is compatible with the PC version: images made on one can be '
      'read on the other.',
  'source_code': 'Documentation and source code:',
  'unexpected_error': 'Unexpected error:\n{error}',
  'how_encrypt': 'Encrypt: type a key twice, choose the file to hide, add PNG images (the more '
      'pixels, the more room: the field turns green when the file fits), then tap Encrypt and '
      'share all the images produced.',
  'how_decrypt': 'Decrypt: type the same key, add exactly the images received (no more, no '
      'less), then tap Decrypt and save the recovered file. The nonce is only needed if it '
      'was not stored in the images.',
  'how_tips': 'Images must stay lossless PNG: never send them as photos in a messaging app, '
      'and do not edit or resize them.',
  'units': 'bits|B|KB|MB|GB',
  'decimal': '.',
  // engine errors (FogException.code)
  'err_bad_data': 'No valid hidden data found: wrong key, wrong image set, or the images were '
      'modified / re-encoded.',
  'err_no_images': 'No usable image.',
  'err_format_not_allowed': 'Image format not allowed (not PNG): {name}',
  'err_unreadable': 'Cannot read the image {name}.',
  'err_not_png': '{name} is not a PNG image (a messaging app may have converted it).',
  'err_identical_images': 'Two images are identical: every image of the set must be unique.',
  'err_too_small': 'The images are too small: the message needs {need} bits, the images offer '
      '{have}.',
  'err_no_nonce': 'No nonce in the images: type it in the Nonce field.',
  'err_different_nonces': 'The images carry different nonces (they do not come from the same '
      'encryption).',
  'err_bad_nonce': 'The nonce is not valid (base64 expected).',
  'err_nonce_length': 'The nonce must be 24 bytes (32 base64 characters).',
  'err_invalid_name': 'Invalid file name.',
  'err_invalid_ext': 'Invalid file extension.',
  'err_name_too_long': 'File name too long.',
  'err_ext_too_long': 'File extension too long.',
  'err_invalid_hidden_name': 'The hidden file name or type contains invalid characters.',
  'err_memory': 'Not enough memory for these images: use smaller or fewer images.',
};

const _fr = {
  // Mail
  'mail': 'Mail',
  'mail_error': 'Mail : {error}',
  'mail_login_title': 'Connecter ta boîte mail',
  'mail_login_text': "Fog utilise ta propre adresse email : tes conversations sont classées par expéditeur. Seuls les "
      "emails envoyés avec Fog, et leurs réponses, s'affichent ici. Ils restent dans ta boîte mail.",
  'mail_not_encrypted': "Les messages normaux sont de simples emails, non chiffrés : les fournisseurs de messagerie "
      "peuvent les lire. Active le mode secret (le cadenas) pour cacher un message dans des images, protégé par une clé.",
  'mail_clear_notice': 'Email ordinaire : non chiffré. Active le cadenas pour le cacher.',
  'mail_sender_not_checked': "Ton fournisseur n'indique pas à Fog si les expéditeurs sont authentiques.",
  'mail_sender_failed': 'Ton fournisseur signale que cet expéditeur est probablement usurpé.',
  'mail_sender_unknown': 'Expéditeur non confirmé',
  'mail_address': 'Ton adresse email',
  'mail_password': 'Mot de passe de ta boîte mail',
  'mail_app_password': "Mot de passe d'application",
  'mail_name': 'Ton nom (facultatif)',
  'mail_name_hint': 'Visible par les personnes à qui tu écris',
  'mail_sign_in': 'Connecter',
  'mail_google': 'Se connecter avec Google',
  'mail_or_other': 'ou avec une autre adresse',
  'mail_use_google': "Pour une adresse Gmail, connecte-toi avec Google : aucun mot de passe à saisir dans Fog.",
  'mail_google_reconnect': 'Se reconnecter avec Google',
  'mail_google_again': 'Google te demande de te reconnecter pour continuer à lire tes emails.',
  'mail_google_refused': "Google ne donne pas à Fog l'accès à cette boîte mail. Reconnecte-toi en acceptant l'accès à Gmail.",
  'mail_google_cancelled': 'Connexion avec Google annulée.',
  'mail_google_other': "Choisis le compte {address}. Pour en utiliser un autre, déconnecte-toi d'abord.",
  'mail_google_error': "La connexion avec Google n'a pas marché : {error}",
  'mail_open_passwords': "Créer un mot de passe d'application",
  'mail_help_gmail': "Gmail n'accepte pas ici ton mot de passe habituel. Crée un « mot de passe d'application » "
      "(16 lettres) pour Fog : la validation en deux étapes doit être activée sur ton compte Google.",
  'mail_help_icloud': "Apple n'accepte pas ici ton mot de passe habituel. Crée un « mot de passe pour application » pour "
      "Fog sur account.apple.com > Connexion et sécurité.",
  'mail_help_yahoo': "Yahoo n'accepte pas ici ton mot de passe habituel. Crée un « mot de passe d'application » pour Fog "
      "dans la page sécurité de ton compte.",
  'mail_help_orange': 'Si Orange refuse : autorise les applis de messagerie dans les paramètres de ta boîte sur orange.fr.',
  'mail_help_gmx': "Autorise d'abord l'accès par POP3 et IMAP dans les paramètres de ta boîte sur le site de GMX.",
  'mail_provider_refused': "{provider} ne laisse pas les autres applis se connecter avec un mot de passe : Fog ne peut pas "
      "encore utiliser cette adresse. Utilise une autre adresse.",
  'mail_servers_text': "Fog ne connaît pas ce fournisseur. Vérifie le nom des serveurs sur son site (la connexion est "
      "toujours chiffrée).",
  'mail_imap': 'Serveur de réception (IMAP)',
  'mail_smtp': "Serveur d'envoi (SMTP)",
  'mail_bad_address': "Cette adresse email n'est pas valide.",
  'mail_no_password': 'Saisis le mot de passe.',
  'mail_bad_server': 'Saisis les deux serveurs, ex. imap.exemple.com et smtp.exemple.com.',
  'mail_bad_login': "Le fournisseur a refusé l'adresse ou le mot de passe.",
  'mail_no_network': 'Le serveur de messagerie ne répond pas. Vérifie ta connexion.',
  'mail_tls': "Pas de connexion sécurisée avec le serveur de messagerie : rien n'a été envoyé.",
  'mail_signed_out': 'Ta boîte mail est déconnectée.',
  'mail_too_big': 'Trop gros pour un email : {max} Mo au plus par fichier.',
  'mail_file_missing': "Ce fichier n'est plus dans la boîte mail.",
  'mail_logout': 'Déconnecter la boîte mail',
  'mail_logout_question': "Déconnecter cette boîte mail de Fog ? Ta connexion est effacée de ce téléphone. Les emails "
      "restent dans ta boîte, et les clés des conversations sont conservées.",
  'mail_new_chat': 'Nouvelle conversation',
  'mail_their_address': 'Adresse email de ton contact',
  'mail_their_name': 'Nom (facultatif)',
  'mail_new_chat_text': "Un contact sans Fog reçoit un email ordinaire, et sa réponse s'affiche ici. Il faut Fog pour lire "
      "un message secret.",
  'mail_no_chats': 'Pas encore de conversation. Commences-en une avec le bouton ci-dessus.',
  'covers_resized': 'Les grandes images ont été réduites, pour tenir dans un email.',
  // Messagerie Telegram
  'messages': 'Messages',
  'tg_setup_title': 'Messagerie Telegram',
  'tg_setup_text': "Cette version de Fog n'a pas d'identifiants d'API Telegram intégrés (version "
      "de développement). Crée-les une fois sur my.telegram.org > « API development tools » et "
      "saisis-les ci-dessous, ou construis Fog avec telegram_api.json pour que les utilisateurs "
      "n'aient qu'à se connecter.",
  'api_id': 'api_id',
  'api_hash': 'api_hash',
  'save': 'Enregistrer',
  'next': 'Suivant',
  'tg_starting': 'Connexion à Telegram...',
  'tg_phone': 'Numéro de téléphone, avec l’indicatif (ex. +33 6 12 34 56 78)',
  'tg_code': 'Code reçu dans Telegram ou par SMS',
  'tg_code_sent': 'Code envoyé pour {phone}',
  'tg_password': 'Mot de passe de la validation en deux étapes',
  'tg_hint': 'Indice : {hint}',
  'tg_unsupported': "Cette étape de connexion n'est pas gérée par Fog (e-mail, inscription...). "
      "Connecte-toi une fois avec l'appli Telegram officielle, puis réessaie.",
  'tg_logout': 'Se déconnecter de Telegram',
  'tg_logout_question': 'Se déconnecter de Telegram sur ce téléphone ? Les clés des conversations '
      'sont conservées.',
  'tg_forget': "Oublier les identifiants d'API",
  'tg_connected': 'Telegram connecté',
  'tg_error': 'Telegram : {error}',
  'retry': 'Réessayer',
  'search': 'Rechercher',
  'no_chats': 'Aucune conversation.',
  'chat_key': 'Clé Fog de cette conversation',
  'set_key': 'Définir la clé',
  'change_key': 'Changer la clé',
  'key_needed': 'Définis la clé Fog partagée avec ce contact (la même sur les deux téléphones, '
      'transmise en dehors de cette conversation) pour lire et envoyer des messages.',
  'key_saved': 'Clé enregistrée.',
  'no_fog_messages': 'Aucun message Fog dans cette conversation pour l’instant.',
  'no_messages': 'Aucun message dans cette conversation pour l’instant.',
  'show_deleted': 'Afficher les comptes supprimés ({n})',
  'deleted_account': 'Compte supprimé · lecture seule',
  'read_only_deleted': 'Ce compte a été supprimé : lecture seule, tu ne peux plus répondre.',
  'last_you': 'Toi : ',
  'last_photo': 'Photo',
  'last_file': 'Fichier',
  'last_message': 'Message',
  'notif_one': 'Nouveau message',
  'notif_many': '{n} nouveaux messages',
  'notif_channel': 'Messages Hermes',
  'notifications': 'Notifications',
  'notifications_hint': "Une notification à l'arrivée d'un message (Telegram ou email) : le nom de la conversation, jamais son contenu.",
  'coffee_question': "Tu aimes l'application ?",
  'coffee_link': 'Offre-moi un café',
  'password_empty': 'Saisis un mot de passe, ou génères-en un.',
  'password_insecure': "Ce mot de passe n'est pas sécurisé : quelqu'un qui récupère les images pourrait "
      "le deviner. Préfère 12 caractères ou plus, de types variés (minuscules, majuscules, chiffres, "
      "symboles), ou génères-en un. Tu peux quand même l'utiliser.",
  'password_insecure_current': "Ce mot de passe n'est pas sécurisé : quelqu'un qui récupère les images "
      "pourrait le deviner. Change la clé pour un mot de passe généré ou un QR code.",
  'no_key_title': 'Pas de clé',
  'no_key_question': "La conversation avec {chat} n'a pas encore de clé Fog : les messages secrets ne "
      "peuvent être ni lus ni envoyés. Définir une clé maintenant ?",
  'later': 'Plus tard',
  'key_choose': "Choisis comment ton contact et toi convenez de la clé. Fais-le en personne, ou "
      "en dehors de cette conversation : qui a la clé peut lire les secrets.",
  'key_mode_qr': 'QR code',
  'key_mode_qr_text': "Fog crée une clé aléatoire de 256 bits (impossible à deviner) et l'affiche en QR "
      "code ; ton contact la scanne avec Fog. Idéalement face à face.",
  'recommended': 'Recommandé',
  'create_qr': 'Créer un QR code',
  'scan_qr': 'Scanner un QR code',
  'key_mode_password': 'Mot de passe',
  'key_mode_password_text': "Un mot de passe que vous connaissez tous les deux : saisi par toi, ou généré "
      "par Fog (16 caractères) et transmis à ton contact.",
  'key_mode_password_button': 'Mot de passe',
  'key_mode_qr_current': 'Clé actuelle : QR code (aléatoire, 256 bits)',
  'key_mode_password_current': 'Clé actuelle : mot de passe',
  'fingerprint': 'Empreinte',
  'fingerprint_hint': "Compare-la avec celle du téléphone de ton contact : même empreinte = même clé. "
      "Elle ne révèle pas la clé.",
  'show_qr_again': 'Réafficher le QR code',
  'show_password_again': 'Réafficher le mot de passe',
  'remove_key': 'Supprimer la clé',
  'remove_key_question': "Supprimer la clé de cette conversation de ce téléphone ? Les secrets de cette "
      "conversation ne pourront plus être lus ni envoyés tant qu'une clé n'est pas redéfinie.",
  'change_key_question': "Changer de clé ? Ton contact doit définir la même nouvelle clé. Les secrets "
      "envoyés avec l'ancienne clé ne pourront plus être lus.",
  'reveal_title': 'Afficher la clé',
  'reveal_question': "Vérifie que personne ne peut voir ton écran. Afficher la clé ?",
  'show': 'Afficher',
  'qr_key_title': 'QR code de la clé',
  'qr_show_new': "Ton contact ouvre cette conversation dans Fog, puis Clé > Scanner un QR code, et scanne "
      "ce code. Enregistrez ensuite la clé sur les deux téléphones et comparez les empreintes.",
  'qr_show_again': "La clé de cette conversation. Ton contact peut la scanner à nouveau (Clé > Scanner "
      "un QR code).",
  'save_key': 'Enregistrer la clé',
  'qr_received': 'Clé reçue',
  'qr_received_text': "Empreinte : {fp}\n\nVérifie que le téléphone de ton contact affiche la même "
      "empreinte, puis enregistre la clé.",
  'camera_title': 'Caméra',
  'camera_why': "Fog a besoin de la caméra pour scanner le QR code de la clé. Les images ne sont ni "
      "enregistrées ni envoyées : seul le code est lu, sur le téléphone.",
  'camera_denied': 'Caméra refusée. Sans elle, utilise le mode Mot de passe.',
  'camera_blocked': "La caméra est bloquée pour Fog. Autorise-la dans les paramètres du téléphone "
      "(Applis > Fog > Autorisations), ou utilise le mode Mot de passe.",
  'allow_camera': 'Autoriser la caméra',
  'open_settings': 'Ouvrir les paramètres',
  'camera_error': 'La caméra ne peut pas démarrer ({error}).',
  'scan_hint': 'Vise le QR code affiché sur le téléphone de ton contact.',
  'qr_not_fog': "Ce QR code n'est pas une clé Fog.",
  'password': 'Mot de passe',
  'password_page_text': "Génère un mot de passe sécurisé de 16 caractères aléatoires, ou saisis celui "
      "convenu avec ton contact. Transmets-le en dehors de cette conversation (en personne, de vive voix).",
  'generate_password': 'Générer un mot de passe',
  'password_share_hint': 'Transmets-le à ton contact en dehors de cette conversation.',
  'password_own': 'Mot de passe',
  'strength_0': 'Très faible · non sécurisé',
  'strength_1': 'Faible · non sécurisé',
  'strength_2': 'Moyen · non sécurisé',
  'strength_3': 'Bon',
  'strength_4': 'Fort',
  'copied_cleared': 'Copié. Le presse-papiers sera vidé dans 1 minute.',
  'decrypt_window': 'Hermes : déchiffrement automatique',
  'decrypt_window_hint': "Fog cherche les secrets de lui-même dans les images de cette période "
      "seulement. Les images plus anciennes ne sont analysées que si tu le demandes (bouton sous "
      "l'image).",
  'window_1': 'Dernière heure',
  'window_6': '6 dernières heures',
  'window_24': 'Dernières 24 heures',
  'window_72': '3 derniers jours',
  'window_168': 'Dernière semaine',
  'search_secret': 'Chercher un message secret',
  'secret_large': 'Message secret volumineux : {n} image(s) · {size}',
  'decrypt_large': 'Déchiffrer',
  'large_title': 'Message secret volumineux',
  'large_question': "Ce secret est réparti sur {n} image(s) : {size} à télécharger. Le déchiffrer "
      "consomme des données mobiles et beaucoup de mémoire ; l'appli peut ralentir, voire se fermer "
      "sur un téléphone qui a peu de mémoire. Déchiffrer quand même ?",
  'secret_large_toast': 'Message secret volumineux reçu',
  'secret_large_from': 'Message secret volumineux reçu · {chat}',
  'menu_crypto': 'Chiffrer · Déchiffrer',
  'menu_hermes': 'Messages : Telegram ou email',
  'logout_short': 'Déconnexion',
  'choose_images': 'Choisir des images',
  'add_images': 'Ajouter des images',
  'hide_file': 'Cacher des fichiers dans des images',
  'hidden_content': 'Caché : {what}',
  'secret_part': 'Fait partie du message secret plus bas',
  'tg_login_title': 'Connecter ton compte Telegram',
  'tg_authorize_text': "Fog se connecte à ton compte comme l'appli Telegram sur un nouvel appareil : "
      "saisis ton numéro et Telegram t'envoie un code (dans l'appli Telegram, ou par SMS). Fog "
      "apparaît ensuite dans Telegram > Paramètres > Appareils, où tu peux lui retirer l'accès à "
      "tout moment.",
  'in_images': 'dans {n} images',
  'attach': 'Envoyer des images ou fichiers',
  'carriers_info': '{n} image(s) · capacité {cap} / nécessaire {need}',
  'kind_video': 'Vidéo',
  'kind_gif': 'GIF',
  'kind_voice': 'Message vocal',
  'kind_sticker': 'Sticker',
  'kind_other': 'Message non affiché par Fog',
  'checking': "Recherche d'un message caché...",
  'secret_received': 'Message secret reçu',
  'secret_sent': 'Message secret envoyé',
  'secret_received_toast': 'Message secret reçu',
  'secret_received_from': 'Message secret reçu · {chat}',
  'open': 'Ouvrir',
  'tap_to_show': 'Touche pour afficher',
  'secret_wrong_key': "Image Fog : illisible avec la clé de cette conversation (ou images manquantes)",
  'secret_no_key': 'Image Fog : définis la clé de cette conversation pour la lire',
  'secret_on': 'Message secret (caché dans des images)',
  'secret_off': 'Revenir aux messages en clair',
  'secret_mode': 'Mode secret : le message, ou des fichiers (trombone), seront cachés dans des images.',
  'secret_hint': 'Message caché',
  'secret_title': 'Envoyer un message secret',
  'secret_explain': "Le secret est réparti sur ces images, envoyées en fichiers (jamais "
      "recompressées). Ton contact voit des images ordinaires ; Fog y trouve le "
      "secret avec la clé de la conversation. Ajoute des images pour un gros fichier.",
  'visible_caption': 'Légende visible (facultatif)',
  'visible_caption_hint': 'Vue par tous, ex. « Regarde cette vue »',
  'send_secret': 'Cacher et envoyer',
  'image_unreadable': 'Cette image est illisible.',
  'write_message': 'Message',
  'send': 'Envoyer',
  'sending': 'Dissimulation et envoi...',
  'fog_message': 'Message Fog',
  'tap_to_read': 'Touche pour lire',
  'reading': 'Lecture...',
  'wrong_key': 'Illisible avec cette clé',
  'hidden_file': 'Fichier caché : {name} ({size})',
  'err_bad_container': "Ce n'est pas un fichier .fog valide.",
  'tagline': 'Un épais brouillard dissipé par un vent léger',
  'encrypt': 'Chiffrer',
  'decrypt': 'Déchiffrer',
  'key': 'Clé',
  'confirm_key': 'Confirmation de la clé',
  'show_key': 'Afficher la clé',
  'hide_key': 'Masquer la clé',
  'nonce_in_metadata': 'Nonce dans les métadonnées',
  'non_native': "Ajout d'images non-natives",
  'non_native_tip': "Activé : les images aux formats cochés dans Paramètres > Conversion "
      "d'images ({formats}) peuvent être ajoutées. Elles sont converties en PNG pendant le "
      "chiffrement ; les fichiers d'origine ne sont pas modifiés.",
  'no_format': 'aucun format activé',
  'yes': 'Oui',
  'no': 'Non',
  'file_to_hide': 'Fichier à cacher',
  'choose': 'Choisir',
  'none': 'Aucun',
  'input_images': "Images d'entrée",
  'add': 'Ajouter',
  'no_sources': 'Aucune image sélectionnée.',
  'capacity_short': '{size} · {n} img',
  'images_short': '{n} img · {size}',
  'fits_short': '✓ OK',
  'fits': 'Le message peut être transmis : il faut {need}, les images peuvent contenir {cap}.',
  'missing': 'Pas assez de place : il manque {missing} (le message demande {need}, les images '
      'peuvent contenir {cap}). Ajoutez des images.',
  'nonce': 'Nonce',
  'nonce_optional': 'facultative (lue dans les images si vide)',
  'sources_title': "Images d'entrée",
  'sources_summary': 'Images : {images} · Taille : {size}',
  'sources_summary_cap': 'Images : {images} · Taille : {size} · Capacité : {capacity}',
  'remove': 'Supprimer',
  'remove_all': 'Tout supprimer',
  'remove_all_question': "Supprimer toutes les images d'entrée de la liste ?",
  'close': 'Fermer',
  'ok': 'OK',
  'cancel': 'Annuler',
  'cancelling': 'Annulation...',
  'large_marker': '⚠ très grande',
  'large_images_warning': 'Attention : ces images sont très grandes. Elles ont été ajoutées, '
      'mais le chiffrement demandera beaucoup de mémoire (au moins {mem}) et peut être lent :'
      '\n\n{list}',
  'images_refused': "Ces images ne peuvent pas être utilisées, elles n'ont pas été ajoutées :"
      "\n\n{list}",
  'reason_unreadable': 'illisible, ou pas une vraie image',
  'reason_format': "format non accepté (activez « Ajout d'images non-natives » et le format "
      "dans Paramètres > Conversion d'images)",
  'reason_not_png': "pas une image PNG (une messagerie l'a peut-être convertie)",
  'enter_key': 'Veuillez saisir une clé.',
  'keys_mismatch': 'Les deux clés ne correspondent pas.',
  'missing_file': 'Veuillez choisir le fichier à cacher.',
  'missing_images': "Veuillez ajouter au moins une image d'entrée.",
  'progress_encrypt': 'Chiffrement en cours',
  'progress_decrypt': 'Déchiffrement en cours',
  'stage_load': 'Chargement des images...',
  'stage_prepare': 'Préparation (ordre des images, clés)...',
  'stage_embed': 'Dissimulation du fichier dans les images...',
  'stage_save': 'Écriture des images...',
  'stage_read': 'Lecture du fichier caché...',
  'stage_write': 'Écriture du fichier retrouvé...',
  'no_cancel_while_saving': "L'écriture a commencé : il n'est plus possible d'annuler.",
  'encrypt_cancelled': "Chiffrement annulé. Aucune image n'a été écrite.",
  'decrypt_cancelled': "Déchiffrement annulé. Aucun fichier n'a été écrit.",
  'done': 'Terminé. {n} images sont prêtes.',
  'done_nonce': "Terminé. La nonce n'est PAS enregistrée dans les images. Gardez-la : sans elle "
      "le fichier est irrécupérable.",
  'send_hint': 'Envoyez toutes les images au destinataire en tant que fichiers (pas en tant que '
      'photos : les messageries convertissent les photos et les données cachées sont perdues), '
      'et donnez-lui la clé par un autre canal.',
  'share_images': 'Partager les images',
  'save_images': 'Enregistrer les images',
  'saved_n': '{n} images enregistrées.',
  'saved_downloads': '{n} images enregistrées dans Téléchargements › {folder}',
  'saved_ios': '{n} images enregistrées dans Fichiers › Sur mon iPhone › {folder}',
  'saved_to': '{n} images enregistrées dans {folder}',
  'save_failed': "Les images n'ont pas pu être enregistrées :\n{error}",
  'copy': 'Copier',
  'copied': 'Copiée',
  'recovered': 'Fichier retrouvé : {name} ({size})',
  'save_file': 'Enregistrer le fichier',
  'share_file': 'Partager le fichier',
  'saved': 'Enregistré.',
  'settings': 'Paramètres',
  'language': 'Langue',
  'conversion': "Conversion d'images",
  'conversion_hint': "Formats convertis en PNG quand « Ajout d'images non-natives » est activé "
      "(partie Chiffrer).",
  'help': 'Aide',
  'how_to': 'Mode d’emploi',
  'about': 'À propos',
  'about_text': "Fog Project cache n'importe quel fichier dans un ensemble d'images PNG, à des "
      "positions secrètes qui dépendent d'une clé. Il est compatible avec la version PC : les "
      "images produites sur l'un se lisent sur l'autre.",
  'source_code': 'Documentation et code source :',
  'unexpected_error': 'Erreur inattendue :\n{error}',
  'how_encrypt': 'Chiffrer : tapez deux fois une clé, choisissez le fichier à cacher, ajoutez '
      'des images PNG (plus il y a de pixels, plus il y a de place : le champ passe au vert '
      'quand le fichier tient), puis touchez Chiffrer et partagez toutes les images produites.',
  'how_decrypt': 'Déchiffrer : tapez la même clé, ajoutez exactement les images reçues (ni plus '
      'ni moins), puis touchez Déchiffrer et enregistrez le fichier retrouvé. La nonce '
      "n'est nécessaire que si elle n'a pas été enregistrée dans les images.",
  'how_tips': 'Les images doivent rester des PNG sans perte : ne les envoyez jamais en tant '
      'que photos dans une messagerie, et ne les modifiez ni ne les redimensionnez.',
  'units': 'bits|o|Ko|Mo|Go',
  'decimal': ',',
  'err_bad_data': 'Aucune donnée cachée valide : mauvaise clé, mauvais ensemble d’images, ou '
      'images modifiées / réencodées.',
  'err_no_images': 'Aucune image utilisable.',
  'err_format_not_allowed': 'Format d’image non accepté (pas PNG) : {name}',
  'err_unreadable': "Impossible de lire l'image {name}.",
  'err_not_png': "{name} n'est pas une image PNG (une messagerie l'a peut-être convertie).",
  'err_identical_images': "Deux images sont identiques : chaque image de l'ensemble doit être "
      "unique.",
  'err_too_small': 'Les images sont trop petites : le message demande {need} bits, les images '
      'en offrent {have}.',
  'err_no_nonce': 'Pas de nonce dans les images : saisissez-la dans le champ Nonce.',
  'err_different_nonces': 'Les images portent des nonces différentes (elles ne viennent pas du '
      'même chiffrement).',
  'err_bad_nonce': "La nonce n'est pas valide (base64 attendu).",
  'err_nonce_length': 'La nonce doit faire 24 octets (32 caractères base64).',
  'err_invalid_name': 'Nom de fichier invalide.',
  'err_invalid_ext': 'Extension de fichier invalide.',
  'err_name_too_long': 'Nom de fichier trop long.',
  'err_ext_too_long': 'Extension de fichier trop longue.',
  'err_invalid_hidden_name': 'Le nom ou le type du fichier caché contient des caractères '
      'invalides.',
  'err_memory': "Pas assez de mémoire pour ces images : utilisez des images plus petites ou "
      "moins nombreuses.",
};

/// Texts of one language.
class Strings {
  final String lang;
  const Strings(this.lang);

  String call(String key, [Map<String, Object> args = const {}]) {
    var s = (lang == 'fr' ? _fr[key] : null) ?? _en[key] ?? key;
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  /// Size in the most readable unit: bits, then bytes, KB, MB, GB (1 KB = 1024 B).
  String size(int bits) {
    final units = call('units').split('|');
    if (bits < 8) return '$bits ${units[0]}';
    var value = bits / 8;
    var unit = 1;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    var text = (unit == 1 || value >= 100) ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
    if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
    return '${text.replaceAll('.', call('decimal'))} ${units[unit]}';
  }
}
