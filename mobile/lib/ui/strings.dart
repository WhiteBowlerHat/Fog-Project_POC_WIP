// English / French texts of the mobile app (same wording as the PC version,
// gui/i18n.py, adapted to a phone).

const languages = {'fr': 'Français', 'en': 'English'};

const _en = {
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
