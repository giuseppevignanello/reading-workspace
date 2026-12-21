// Bundled interface copy. Values are Italian, Catalan, Spanish; keys are English.
const messages = <String, List<String>>{
  'Share document': [
    'Condividi documento',
    'Comparteix el document',
    'Compartir documento',
  ],
  'Download document': [
    'Scarica documento',
    'Descarrega el document',
    'Descargar documento',
  ],
  'Share': ['Condividi', 'Comparteix', 'Compartir'],
  'Download': ['Scarica', 'Descarrega', 'Descargar'],
  'Local translation': [
    'Traduzione locale',
    'Traducció local',
    'Traducción local',
  ],
  'Source language': [
    'Lingua originale',
    'Llengua original',
    'Idioma original',
  ],
  'Target language': [
    'Lingua di destinazione',
    'Llengua de destinació',
    'Idioma de destino',
  ],
  'Translate': ['Traduci', 'Tradueix', 'Traducir'],
  'Translate selection': [
    'Traduci selezione',
    'Tradueix la selecció',
    'Traducir selección',
  ],
  'Show original': [
    'Mostra originale',
    'Mostra l’original',
    'Mostrar original',
  ],
  'Show translation': [
    'Mostra traduzione',
    'Mostra la traducció',
    'Mostrar traducción',
  ],
  'Preparing translation…': [
    'Preparazione traduzione…',
    'Preparant la traducció…',
    'Preparando traducción…',
  ],
  'Translating…': ['Traduzione…', 'Traduint…', 'Traduciendo…'],
  'Translation complete': [
    'Traduzione completata',
    'Traducció completada',
    'Traducción completada',
  ],
  'Translation failed': [
    'Traduzione non riuscita',
    'La traducció ha fallat',
    'Error de traducción',
  ],
  'Translation stopped': [
    'Traduzione interrotta',
    'Traducció aturada',
    'Traducción detenida',
  ],
  'Not enough available memory for local translation. Close other apps and try again.':
      [
        'Memoria disponibile insufficiente per la traduzione locale. Chiudi altre app e riprova.',
        'No hi ha prou memòria disponible per a la traducció local. Tanca altres aplicacions i torna-ho a provar.',
        'No hay suficiente memoria disponible para la traducción local. Cierra otras aplicaciones e inténtalo de nuevo.',
      ],
  'The previous translation ended unexpectedly. Memory may be insufficient or the local engine may have failed. Close other apps before retrying. Your originals and notes are unchanged.':
      [
        'La traduzione precedente è terminata in modo imprevisto. La memoria potrebbe essere insufficiente oppure il motore locale potrebbe aver avuto un errore. Chiudi altre app prima di riprovare. Originali e note sono invariati.',
        'La traducció anterior ha acabat inesperadament. Pot faltar memòria o pot haver fallat el motor local. Tanca altres aplicacions abans de tornar-ho a provar. Els originals i les notes no han canviat.',
        'La traducción anterior terminó inesperadamente. Puede faltar memoria o haber fallado el motor local. Cierra otras aplicaciones antes de reintentar. Los originales y las notas no han cambiado.',
      ],
  'Close': ['Chiudi', 'Tanca', 'Cerrar'],
  'Download Mozilla models when needed. Translation stays on this device.': [
    'Scarica i modelli Mozilla necessari. La traduzione avviene sul dispositivo.',
    'Baixa els models Mozilla necessaris. La traducció es fa al dispositiu.',
    'Descarga los modelos Mozilla necesarios. La traducción se realiza en el dispositivo.',
  ],
  'Copy': ['Copia', 'Copia', 'Copiar'],
  'Highlight color': [
    'Colore evidenziazione',
    'Color de ressaltat',
    'Color de resaltado',
  ],
  'Change highlight color': [
    'Cambia colore evidenziazione',
    'Canvia el color de ressaltat',
    'Cambiar color de resaltado',
  ],
  'Yellow': ['Giallo', 'Groc', 'Amarillo'],
  'Green': ['Verde', 'Verd', 'Verde'],
  'Blue': ['Blu', 'Blau', 'Azul'],
  'Pink': ['Rosa', 'Rosa', 'Rosa'],
  'Orange': ['Arancione', 'Taronja', 'Naranja'],
  'This highlight changed. Select it again.': [
    'Questa evidenziazione è cambiata. Selezionala di nuovo.',
    'Aquest ressaltat ha canviat. Torna a seleccionar-lo.',
    'Este resaltado ha cambiado. Selecciónalo de nuevo.',
  ],
  'Justified': ['Giustificato', 'Justificat', 'Justificado'],
  'Right': ['Destra', 'Dreta', 'Derecha'],
  'Center': ['Centro', 'Centre', 'Centro'],
  'Left': ['Sinistra', 'Esquerra', 'Izquierda'],
  'Text alignment': [
    'Allineamento del testo',
    'Alineació del text',
    'Alineación del texto',
  ],
  'Preparing the voice… Playback will start shortly.': [
    'Preparazione della voce… La lettura inizierà tra poco.',
    'Preparant la veu… La lectura començarà aviat.',
    'Preparando la voz… La lectura comenzará en breve.',
  ],
  'Removing voice…': [
    'Rimozione della voce…',
    'Eliminant la veu…',
    'Eliminando la voz…',
  ],
  'Offline reading voices': [
    'Voci di lettura offline',
    'Veus de lectura fora de línia',
    'Voces de lectura sin conexión',
  ],
  'Reading voice / model': [
    'Voce / modello di lettura',
    'Veu / model de lectura',
    'Voz / modelo de lectura',
  ],
  'Audio buffer': [
    'Buffer audio',
    'Memòria intermèdia d’àudio',
    'Búfer de audio',
  ],
  'Audio settings are still loading. Close this message and try again.': [
    'Le impostazioni audio stanno ancora caricando. Chiudi questo messaggio e riprova.',
    'Les configuracions d’àudio encara s’estan carregant. Tanca aquest missatge i torna-ho a provar.',
    'Los ajustes de audio todavía se están cargando. Cierra este mensaje y vuelve a intentarlo.',
  ],
  'Download only the voices you need. After installation, reading works without internet. Your documents and notes never leave this device.':
      [
        'Scarica solo le voci che ti servono. Dopo l’installazione, la lettura funziona senza internet. Documenti e note restano sul dispositivo.',
        'Descarrega només les veus que necessites. Després de la instal·lació, la lectura funciona sense internet. Els documents i les notes es queden al dispositiu.',
        'Descarga solo las voces que necesitas. Tras la instalación, la lectura funciona sin internet. Los documentos y las notas permanecen en el dispositivo.',
      ],
  'Voice downloads connect to GitHub. Reading voices do not install dictation languages.':
      [
        'Il download delle voci si collega a GitHub. Le voci di lettura non installano le lingue per la dettatura.',
        'La descàrrega de veus es connecta a GitHub. Les veus de lectura no instal·len els idiomes de dictat.',
        'La descarga de voces se conecta a GitHub. Las voces de lectura no instalan los idiomas de dictado.',
      ],
  'Could not read installed voices. Reopen this screen to retry.': [
    'Impossibile leggere le voci installate. Riapri questa schermata per riprovare.',
    'No s’han pogut llegir les veus instal·lades. Torna a obrir aquesta pantalla.',
    'No se han podido leer las voces instaladas. Vuelve a abrir esta pantalla.',
  ],
  'Could not remove this voice. Try again.': [
    'Impossibile rimuovere la voce. Riprova.',
    'No s’ha pogut eliminar la veu. Torna-ho a provar.',
    'No se ha podido eliminar la voz. Inténtalo de nuevo.',
  ],
  'Voice download or verification failed. Check your connection and free space, then retry.':
      [
        'Download o verifica della voce non riusciti. Controlla connessione e spazio libero, poi riprova.',
        'La descàrrega o la verificació de la veu ha fallat. Comprova la connexió i l’espai lliure i torna-ho a provar.',
        'Ha fallado la descarga o verificación de la voz. Comprueba la conexión y el espacio libre e inténtalo de nuevo.',
      ],
  'Installed · {v0}': [
    'Installata · {v0}',
    'Instal·lada · {v0}',
    'Instalada · {v0}',
  ],
  '{v0} download · about 37 MB installed': [
    '{v0} da scaricare · circa 37 MB installati',
    '{v0} de descàrrega · uns 37 MB instal·lats',
    '{v0} de descarga · unos 37 MB instalados',
  ],
  '{v0} download · about 145 MB installed': [
    '{v0} da scaricare · circa 145 MB installati',
    '{v0} per descarregar · uns 145 MB instal·lats',
    '{v0} de descarga · unos 145 MB instalados',
  ],
  'Verifying and installing…': [
    'Verifica e installazione…',
    'Verificant i instal·lant…',
    'Verificando e instalando…',
  ],
  'Downloading…': ['Download…', 'Descarregant…', 'Descargando…'],
  'Cancel download': [
    'Annulla download',
    'Cancel·la la descàrrega',
    'Cancelar descarga',
  ],
  'Remove voice': ['Rimuovi voce', 'Elimina la veu', 'Eliminar voz'],
  'Download voice': ['Scarica voce', 'Descarrega la veu', 'Descargar voz'],
  'Supertonic model use conditions': [
    'Condizioni d’uso del modello Supertonic',
    'Condicions d’ús del model Supertonic',
    'Condiciones de uso del modelo Supertonic',
  ],
  'Supertonic is an offline synthetic voice model. By downloading it, you confirm that you will use generated speech responsibly and comply with its ethical restrictions. Do not use it for non-consensual impersonation, deception, harassment or harmful content. The model license and notices remain available in Voice credits and Open-source licenses.':
      [
        'Supertonic è un modello vocale sintetico offline. Scaricandolo confermi che userai la voce generata responsabilmente e nel rispetto delle sue restrizioni etiche. Non usarlo per impersonificazione non consensuale, inganno, molestie o contenuti dannosi. La licenza e gli avvisi del modello restano disponibili nelle attribuzioni della voce e nelle licenze open source.',
        'Supertonic és un model de veu sintètica fora de línia. En descarregar-lo confirmes que faràs servir la veu generada de manera responsable i d’acord amb les seves restriccions ètiques. No l’utilitzis per a suplantació no consentida, engany, assetjament ni contingut nociu. La llicència i els avisos del model continuen disponibles als crèdits de la veu i a les llicències de codi obert.',
        'Supertonic es un modelo de voz sintética sin conexión. Al descargarlo confirmas que usarás la voz generada de forma responsable y respetando sus restricciones éticas. No lo uses para suplantación no consentida, engaño, acoso ni contenido dañino. La licencia y los avisos del modelo siguen disponibles en los créditos de la voz y en las licencias de código abierto.',
      ],
  'I accept the Supertonic ethical use conditions': [
    'Accetto le condizioni d’uso etiche di Supertonic',
    'Accepto les condicions d’ús ètiques de Supertonic',
    'Acepto las condiciones de uso éticas de Supertonic',
  ],
  'Accept and download': [
    'Accetta e scarica',
    'Accepta i descarrega',
    'Aceptar y descargar',
  ],
  'Voice credits': [
    'Attribuzioni della voce',
    'Crèdits de la veu',
    'Créditos de la voz',
  ],
  'Installed system voices remain available in the reader. Removing a downloaded voice stops listening and keeps your documents, notes and reading position.':
      [
        'Le voci di sistema installate restano disponibili nel lettore. Rimuovere una voce scaricata interrompe l’ascolto e conserva documenti, note e posizione di lettura.',
        'Les veus del sistema instal·lades continuen disponibles al lector. Eliminar una veu descarregada atura l’escolta i conserva els documents, les notes i la posició de lectura.',
        'Las voces del sistema instaladas siguen disponibles en el lector. Eliminar una voz descargada detiene la escucha y conserva los documentos, las notas y la posición de lectura.',
      ],
  'Open-source licenses': [
    'Licenze open source',
    'Llicències de codi obert',
    'Licencias de código abierto',
  ],
  "{v0} words": ["{v0} parole", "{v0} paraules", "{v0} palabras"],
  "Hide keyboard": ["Nascondi tastiera", "Amaga el teclat", "Ocultar teclado"],
  "Attached notes ({v0})": [
    "Note allegate ({v0})",
    "Notes adjuntes ({v0})",
    "Notas adjuntas ({v0})",
  ],
  "Invalid MOBI file.": [
    "File MOBI non valido.",
    "Fitxer MOBI no vàlid.",
    "Archivo MOBI no válido.",
  ],
  "DRM-protected MOBI books are not supported.": [
    "I libri MOBI protetti da DRM non sono supportati.",
    "Els llibres MOBI protegits amb DRM no són compatibles.",
    "Los libros MOBI protegidos con DRM no son compatibles.",
  ],
  "KF8-only MOBI books are not supported. Use EPUB.": [
    "I libri MOBI solo KF8 non sono supportati. Usa EPUB.",
    "Els llibres MOBI només KF8 no són compatibles. Utilitza EPUB.",
    "Los libros MOBI solo KF8 no son compatibles. Usa EPUB.",
  ],
  "Unsupported MOBI compression. Use EPUB.": [
    "Compressione MOBI non supportata. Usa EPUB.",
    "Compressió MOBI no compatible. Utilitza EPUB.",
    "Compresión MOBI no compatible. Usa EPUB.",
  ],
  "Unsupported MOBI text encoding.": [
    "Codifica del testo MOBI non supportata.",
    "Codificació del text MOBI no compatible.",
    "Codificación del texto MOBI no compatible.",
  ],
  "MOBI text exceeds the 2 MiB processing limit.": [
    "Il testo MOBI supera il limite di elaborazione di 2 MiB.",
    "El text MOBI supera el límit de processament de 2 MiB.",
    "El texto MOBI supera el límite de procesamiento de 2 MiB.",
  ],
  "MOBI text exceeds processing limits.": [
    "Il testo MOBI supera i limiti di elaborazione.",
    "El text MOBI supera els límits de processament.",
    "El texto MOBI supera los límites de procesamiento.",
  ],
  "MOBI contains no readable text.": [
    "Il file MOBI non contiene testo leggibile.",
    "El fitxer MOBI no conté text llegible.",
    "El archivo MOBI no contiene texto legible.",
  ],

  'Images': ['Immagini', 'Imatges', 'Imágenes'],
  'Set featured image': [
    'Imposta immagine di evidenza',
    'Tria la imatge destacada',
    'Elegir imagen destacada',
  ],
  'Images must be at most 2 MiB.': [
    'Le immagini devono essere al massimo di 2 MiB.',
    'Les imatges han de tenir com a màxim 2 MiB.',
    'Las imágenes deben ocupar como máximo 2 MiB.',
  ],
  'Choose a PNG, JPEG, GIF or WebP image.': [
    'Scegli un’immagine PNG, JPEG, GIF o WebP.',
    'Tria una imatge PNG, JPEG, GIF o WebP.',
    'Elige una imagen PNG, JPEG, GIF o WebP.',
  ],
  'This image is too large for this source. Choose a smaller image.': [
    'Questa immagine è troppo grande per questa fonte. Scegli un’immagine più piccola.',
    'Aquesta imatge és massa gran per a aquesta font. Tria una imatge més petita.',
    'Esta imagen es demasiado grande para esta fuente. Elige una imagen más pequeña.',
  ],
  'Source no longer exists.': [
    'La fonte non esiste più.',
    'La font ja no existeix.',
    'La fuente ya no existe.',
  ],
  "Delete source and notes?": [
    "Eliminare fonte e note?",
    "Vols eliminar la font i les notes?",
    "¿Eliminar fuente y notas?",
  ],
  "Delete source and notes": [
    "Elimina fonte e note",
    "Elimina la font i les notes",
    "Eliminar fuente y notas",
  ],
  "This deletes the source and its notes notebook. Historical copies already attached to writing documents remain available. This cannot be undone.":
      [
        "La fonte e il suo quaderno di note verranno eliminati. Le copie storiche già allegate ai documenti resteranno disponibili. L’operazione non può essere annullata.",
        "S’eliminaran la font i el seu quadern de notes. Les còpies històriques ja adjuntades als documents continuaran disponibles. Aquesta acció no es pot desfer.",
        "Se eliminarán la fuente y su cuaderno de notas. Las copias históricas ya adjuntas a documentos seguirán disponibles. Esta acción no se puede deshacer.",
      ],
  "External sources cannot have passage anchors.": [
    "I testi senza file non possono avere ancoraggi a un passaggio.",
    "Els textos sense fitxer no poden tenir ancoratges a un passatge.",
    "Los textos sin archivo no pueden tener anclajes a un pasaje.",
  ],
  "Source location is too long.": [
    "Il riferimento alla pagina o al capitolo è troppo lungo.",
    "La referència a la pàgina o al capítol és massa llarga.",
    "La referencia a la página o al capítulo es demasiado larga.",
  ],
  "Source details are too long.": [
    "I dettagli della fonte sono troppo lunghi.",
    "Les dades de la font són massa llargues.",
    "Los datos de la fuente son demasiado largos.",
  ],
  "Choose a source title up to 255 characters.": [
    "Scegli un titolo della fonte di massimo 255 caratteri.",
    "Tria un títol de la font de fins a 255 caràcters.",
    "Elige un título de fuente de hasta 255 caracteres.",
  ],
  "Save a link, import a file or add a paper book.": [
    "Salva un link, importa un file o aggiungi un libro cartaceo.",
    "Desa un enllaç, importa un fitxer o afegeix un llibre en paper.",
    "Guarda un enlace, importa un archivo o añade un libro en papel.",
  ],
  "Open a source to take notes, with or without a file.": [
    "Apri una fonte per prendere appunti, con o senza file.",
    "Obre una font per prendre notes, amb fitxer o sense.",
    "Abre una fuente para tomar notas, con o sin archivo.",
  ],
  "Open notebook": ["Apri quaderno", "Obre el quadern", "Abrir cuaderno"],
  "Save and add to document": [
    "Salva e aggiungi a un documento",
    "Desa i afegeix a un document",
    "Guardar y añadir a un documento",
  ],
  "e.g. pp. 24–26, chapter 3": [
    "Es. pp. 24–26, capitolo 3",
    "P. ex. pàg. 24–26, capítol 3",
    "P. ej. pp. 24–26, capítulo 3",
  ],
  "Page or chapter (optional)": [
    "Pagina o capitolo (facoltativo)",
    "Pàgina o capítol (opcional)",
    "Página o capítulo (opcional)",
  ],
  "Capture an idea, then add it to a document alongside your other sources.": [
    "Annota un’idea, poi aggiungila a un documento insieme agli altri testi.",
    "Anota una idea i afegeix-la a un document amb els altres textos.",
    "Anota una idea y añádela a un documento junto a los otros textos.",
  ],
  "Source without a file": [
    "Fonte senza file",
    "Font sense fitxer",
    "Fuente sin archivo",
  ],
  "Source notebook": [
    "Quaderno della fonte",
    "Quadern de la font",
    "Cuaderno de la fuente",
  ],
  "Create notebook": ["Crea quaderno", "Crea un quadern", "Crear cuaderno"],
  "Edition or bibliographic details (optional)": [
    "Edizione o dettagli bibliografici (facoltativi)",
    "Edició o dades bibliogràfiques (opcionals)",
    "Edición o datos bibliográficos (opcionales)",
  ],
  "Author (optional)": [
    "Autore (facoltativo)",
    "Autor (opcional)",
    "Autor (opcional)",
  ],
  "Source title": [
    "Titolo della fonte",
    "Títol de la font",
    "Título de la fuente",
  ],
  "Keep notes on a paper book or any source outside the app.": [
    "Prendi appunti su un libro cartaceo o su qualsiasi fonte esterna all’app.",
    "Pren notes sobre un llibre en paper o qualsevol font externa a l’app.",
    "Toma notas sobre un libro en papel o cualquier fuente externa a la app.",
  ],
  "Add a source without a file": [
    "Aggiungi una fonte senza file",
    "Afegeix una font sense fitxer",
    "Añadir una fuente sin archivo",
  ],
  "Added to document": [
    "Aggiunta al documento",
    "Afegida al document",
    "Añadida al documento",
  ],
  "Home": ["Home", "Inici", "Inicio"],
  "Documents": ["Documenti", "Documents", "Documentos"],
  "Search": ["Cerca", "Cerca", "Buscar"],
  "Collections": ["Raccolte", "Col·leccions", "Colecciones"],
  "Library": ["Biblioteca", "Biblioteca", "Biblioteca"],
  "Settings": ["Impostazioni", "Configuració", "Ajustes"],
  "Import PDF, EPUB, MOBI or text": [
    "Importa PDF, EPUB, MOBI o testo",
    "Importa PDF, EPUB, MOBI o text",
    "Importar PDF, EPUB, MOBI o texto",
  ],
  "Export document": [
    "Esporta documento",
    "Exporta el document",
    "Exportar documento",
  ],
  "Delete file and notes": [
    "Elimina file e note",
    "Elimina el fitxer i les notes",
    "Eliminar archivo y notas",
  ],
  "Create empty document": [
    "Crea documento vuoto",
    "Crea un document buit",
    "Crear documento vacío",
  ],
  "Drafts": ["Bozze", "Esborranys", "Borradores"],
  "Untitled document": [
    "Documento senza titolo",
    "Document sense títol",
    "Documento sin título",
  ],
  "Delete document": [
    "Elimina documento",
    "Elimina el document",
    "Eliminar documento",
  ],
  "Source notebooks": [
    "Quaderni dei testi",
    "Quaderns dels textos",
    "Cuadernos de textos",
  ],
  "Select a passage in a source to add a note.": [
    "Seleziona un passaggio in una fonte per aggiungere una nota.",
    "Selecciona un passatge d’una font per afegir una nota.",
    "Selecciona un pasaje de una fuente para añadir una nota.",
  ],
  "{v0} — notes": ["{v0} — note", "{v0} — notes", "{v0} — notas"],
  "Existing note": ["Nota esistente", "Nota existent", "Nota existente"],
  "Search downloaded sources and notes": [
    "Cerca nei testi scaricati e nelle note",
    "Cerca als textos baixats i les notes",
    "Buscar en textos descargados y notas",
  ],
  "All saved sources": [
    "Tutti i testi salvati",
    "Tots els textos desats",
    "Todos los textos guardados",
  ],
  "New": ["Nuova", "Nova", "Nueva"],
  "Upload Document": [
    "Importa documento",
    "Importa un document",
    "Importar documento",
  ],
  "Save Link": ["Salva link", "Desa un enllaç", "Guardar enlace"],
  "Close add actions": [
    "Chiudi opzioni di aggiunta",
    "Tanca les opcions d’addició",
    "Cerrar opciones para añadir",
  ],
  "Add document or link": [
    "Aggiungi documento o link",
    "Afegeix un document o enllaç",
    "Añadir documento o enlace",
  ],
  "Import local backup": [
    "Importa backup locale",
    "Importa una còpia local",
    "Importar copia local",
  ],
  "The selected backup is unavailable.": [
    "Il backup selezionato non è disponibile.",
    "La còpia seleccionada no està disponible.",
    "La copia seleccionada no está disponible.",
  ],
  "Backup must be at most 256 MiB.": [
    "Il backup non può superare 256 MiB.",
    "La còpia no pot superar els 256 MiB.",
    "La copia no puede superar los 256 MiB.",
  ],
  "Open this backup?": [
    "Aprire questo backup?",
    "Vols obrir aquesta còpia?",
    "¿Abrir esta copia?",
  ],
  "The backup opens as a separate local workspace with its files, notes and settings. Your current workspace is kept. You can open it again from Settings → Open a previous local workspace.":
      [
        "Il backup si apre come spazio locale separato, con file, note e impostazioni. Lo spazio attuale viene conservato. Puoi riaprirlo da Impostazioni → Apri uno spazio locale precedente.",
        "La còpia s’obre com un espai local separat, amb fitxers, notes i configuració. Es conserva l’espai actual. El pots tornar a obrir a Configuració → Obre un espai local anterior.",
        "La copia se abre como un espacio local separado, con archivos, notas y ajustes. Se conserva el espacio actual. Puedes volver a abrirlo en Ajustes → Abrir un espacio local anterior.",
      ],
  "Cancel": ["Annulla", "Cancel·la", "Cancelar"],
  "Import": ["Importa", "Importa", "Importar"],
  "Previous local workspaces": [
    "Spazi locali precedenti",
    "Espais locals anteriors",
    "Espacios locales anteriores",
  ],
  "No previous workspaces.": [
    "Nessuno spazio precedente.",
    "No hi ha espais anteriors.",
    "No hay espacios anteriores.",
  ],
  "Local workspace {v0}": [
    "Spazio locale {v0}",
    "Espai local {v0}",
    "Espacio local {v0}",
  ],
  "This local workspace is no longer available.": [
    "Questo spazio locale non è più disponibile.",
    "Aquest espai local ja no està disponible.",
    "Este espacio local ya no está disponible.",
  ],
  "Dark theme": ["Tema scuro", "Tema fosc", "Tema oscuro"],
  "Quolivra Premium": [
    "Quolivra Premium",
    "Quolivra Premium",
    "Quolivra Premium",
  ],
  "Connect Premium": ["Collega Premium", "Connecta Premium", "Conecta Premium"],
  "Sign in with your existing Premium account to sync this local workspace.": [
    "Accedi con il tuo account Premium per sincronizzare questo spazio locale.",
    "Inicia sessió amb el teu compte Premium per sincronitzar aquest espai local.",
    "Inicia sesión con tu cuenta Premium para sincronizar este espacio local.",
  ],
  "Connect and sync": [
    "Collega e sincronizza",
    "Connecta i sincronitza",
    "Conecta y sincroniza",
  ],
  "Sync now": ["Sincronizza ora", "Sincronitza ara", "Sincroniza ahora"],
  "Disconnect Premium": [
    "Disconnetti Premium",
    "Desconnecta Premium",
    "Desconecta Premium",
  ],
  "Wait for the current sync to finish.": [
    "Attendi la fine della sincronizzazione.",
    "Espera que acabi la sincronització.",
    "Espera a que termine la sincronización.",
  ],
  "Opens in your browser": [
    "Si apre nel browser",
    "S’obre al navegador",
    "Se abre en el navegador",
  ],
  "Coming soon on the web": [
    "Presto sul web",
    "Aviat al web",
    "Próximamente en la web",
  ],
  "Local data": ["Dati locali", "Dades locals", "Datos locales"],
  "Your reading, files and notes are stored on this device.": [
    "Letture, file e note sono conservati su questo dispositivo.",
    "Les lectures, els fitxers i les notes es desen en aquest dispositiu.",
    "Las lecturas, los archivos y las notas se guardan en este dispositivo.",
  ],
  "Export all local data": [
    "Esporta tutti i dati locali",
    "Exporta totes les dades locals",
    "Exportar todos los datos locales",
  ],
  "Open a previous local workspace": [
    "Apri uno spazio locale precedente",
    "Obre un espai local anterior",
    "Abrir un espacio local anterior",
  ],
  "Source or workspace changed; transcription is retained.": [
    "La fonte o lo spazio è cambiato; la trascrizione è conservata.",
    "La font o l’espai ha canviat; es conserva la transcripció.",
    "La fuente o el espacio ha cambiado; se conserva la transcripción.",
  ],
  "Discard unsaved note changes?": [
    "Scartare le modifiche non salvate alla nota?",
    "Vols descartar els canvis no desats de la nota?",
    "¿Descartar los cambios sin guardar de la nota?",
  ],
  "Keep writing": [
    "Continua a scrivere",
    "Continua escrivint",
    "Seguir escribiendo",
  ],
  "Discard": ["Scarta", "Descarta", "Descartar"],
  "All source notes": [
    "Tutte le note della fonte",
    "Totes les notes de la font",
    "Todas las notas de la fuente",
  ],
  "Close editor": ["Chiudi editor", "Tanca l’editor", "Cerrar editor"],
  "At the current reading position": [
    "Alla posizione di lettura attuale",
    "A la posició de lectura actual",
    "En la posición de lectura actual",
  ],
  "No notes at this position.": [
    "Nessuna nota in questa posizione.",
    "No hi ha notes en aquesta posició.",
    "No hay notas en esta posición.",
  ],
  "Delete note": ["Elimina nota", "Elimina la nota", "Eliminar nota"],
  "New note": ["Nuova nota", "Nota nova", "Nueva nota"],
  "Editing note": ["Modifica nota", "Edició de la nota", "Editando nota"],
  "New note here": ["Nuova nota qui", "Nota nova aquí", "Nueva nota aquí"],
  "Source note": ["Nota della fonte", "Nota de la font", "Nota de la fuente"],
  "Saving…": ["Salvataggio…", "Desant…", "Guardando…"],
  "Save note": ["Salva nota", "Desa la nota", "Guardar nota"],
  "Update note": ["Aggiorna nota", "Actualitza la nota", "Actualizar nota"],
  "Add to document": [
    "Aggiungi al documento",
    "Afegeix al document",
    "Añadir al documento",
  ],
  "Add note": ["Aggiungi nota", "Afegeix una nota", "Añadir nota"],
  "Remove highlight": [
    "Rimuovi evidenziazione",
    "Elimina el ressaltat",
    "Quitar resaltado",
  ],
  "Highlight": ["Evidenzia", "Ressalta", "Resaltar"],
  "Reader settings": [
    "Impostazioni del lettore",
    "Configuració del lector",
    "Ajustes del lector",
  ],
  "Close reader settings": [
    "Chiudi impostazioni del lettore",
    "Tanca la configuració del lector",
    "Cerrar ajustes del lector",
  ],
  "Reading mode": ["Modalità di lettura", "Mode de lectura", "Modo de lectura"],
  "Vertical scrolling": [
    "Scorrimento verticale",
    "Desplaçament vertical",
    "Desplazamiento vertical",
  ],
  "Page turning": ["Pagine", "Pàgines", "Páginas"],
  "Speed reading": ["Lettura rapida", "Lectura ràpida", "Lectura rápida"],
  "One word at a time · adjustable speed": [
    "Una parola alla volta · velocità regolabile",
    "Una paraula cada vegada · velocitat ajustable",
    "Una palabra cada vez · velocidad ajustable",
  ],
  "Guided reading": ["Lettura guidata", "Lectura guiada", "Lectura guiada"],
  "Follow highlighted sentences or lines": [
    "Segui le frasi o le righe evidenziate",
    "Segueix les frases o línies ressaltades",
    "Sigue las frases o líneas resaltadas",
  ],
  "Find in text": ["Trova nel testo", "Cerca al text", "Buscar en el texto"],
  "Collections and tags": [
    "Raccolte e tag",
    "Col·leccions i etiquetes",
    "Colecciones y etiquetas",
  ],
  "Audio settings": [
    "Impostazioni audio",
    "Configuració d’àudio",
    "Ajustes de audio",
  ],
  "Add note here": [
    "Aggiungi nota qui",
    "Afegeix una nota aquí",
    "Añadir nota aquí",
  ],
  "Notes here ({v0}) or add note": [
    "Note qui ({v0}) o aggiungi nota",
    "Notes aquí ({v0}) o afegeix-ne una",
    "Notas aquí ({v0}) o añadir nota",
  ],
  "Reading position": [
    "Posizione di lettura",
    "Posició de lectura",
    "Posición de lectura",
  ],
  "Notes at passage {v0}": [
    "Note al passaggio {v0}",
    "Notes al passatge {v0}",
    "Notas en el pasaje {v0}",
  ],
  "Reading settings": [
    "Impostazioni di lettura",
    "Configuració de lectura",
    "Ajustes de lectura",
  ],
  "Images and links": [
    "Immagini e link",
    "Imatges i enllaços",
    "Imágenes y enlaces",
  ],
  "Open original source ↗": [
    "Apri fonte originale ↗",
    "Obre la font original ↗",
    "Abrir fuente original ↗",
  ],
  "Saved. Readable content will be prepared when online.": [
    "Salvato. Il contenuto leggibile verrà preparato quando sarai online.",
    "Desat. El contingut llegible es prepararà quan hi hagi connexió.",
    "Guardado. El contenido legible se preparará cuando haya conexión.",
  ],
  "Content {v0}. {v1}": [
    "Contenuto {v0}. {v1}",
    "Contingut {v0}. {v1}",
    "Contenido {v0}. {v1}",
  ],
  "Retry extraction": [
    "Riprova estrazione",
    "Torna a provar l’extracció",
    "Reintentar extracción",
  ],
  "Original PDF": ["PDF originale", "PDF original", "PDF original"],
  "Read PDF full screen": [
    "Leggi PDF a schermo intero",
    "Llegeix el PDF a pantalla completa",
    "Leer PDF a pantalla completa",
  ],
  "Extracted text": ["Testo estratto", "Text extret", "Texto extraído"],
  "Use the original PDF above for its page layout, titles, and figures. Extracted text supports highlights and notes; columns and formatting may differ.":
      [
        "Usa il PDF originale sopra per impaginazione, titoli e figure. Il testo estratto supporta evidenziazioni e note; colonne e formattazione possono differire.",
        "Consulta el PDF original de dalt per veure la disposició, els títols i les figures. El text extret admet ressaltats i notes; les columnes i el format poden variar.",
        "Consulta el PDF original de arriba para ver la disposición, los títulos y las figuras. El texto extraído admite resaltados y notas; las columnas y el formato pueden variar.",
      ],
  "Page {v0}": ["Pagina {v0}", "Pàgina {v0}", "Página {v0}"],
  "Highlighted: {v0}": [
    "Evidenziato: {v0}",
    "Ressaltat: {v0}",
    "Resaltado: {v0}",
  ],
  "Add passage note": [
    "Aggiungi nota al passaggio",
    "Afegeix una nota al passatge",
    "Añadir nota al pasaje",
  ],
  "Mark complete": [
    "Segna come completato",
    "Marca com a completat",
    "Marcar como completado",
  ],
  "Source notes": [
    "Note della fonte",
    "Notes de la font",
    "Notas de la fuente",
  ],
  "Edit note": ["Modifica nota", "Edita la nota", "Editar nota"],
  "Go to passage": ["Vai al passaggio", "Ves al passatge", "Ir al pasaje"],
  "Add to draft": [
    "Aggiungi alla bozza",
    "Afegeix a l’esborrany",
    "Añadir al borrador",
  ],
  "Select text in a passage and choose Add passage note.": [
    "Seleziona il testo di un passaggio e scegli Aggiungi nota al passaggio.",
    "Selecciona text d’un passatge i tria Afegeix una nota al passatge.",
    "Selecciona texto de un pasaje y elige Añadir nota al pasaje.",
  ],
  "Organize source": [
    "Organizza fonte",
    "Organitza la font",
    "Organizar fuente",
  ],
  "Tags, separated by commas": [
    "Tag separati da virgole",
    "Etiquetes separades per comes",
    "Etiquetas separadas por comas",
  ],
  "Save": ["Salva", "Desa", "Guardar"],
  "Start from section": [
    "Inizia dalla sezione",
    "Comença des de la secció",
    "Empezar desde la sección",
  ],
  "Use current reading section": [
    "Usa la sezione di lettura attuale",
    "Utilitza la secció de lectura actual",
    "Usar la sección de lectura actual",
  ],
  "Stop and close listening": [
    "Interrompi e chiudi l’ascolto",
    "Atura i tanca la reproducció",
    "Detener y cerrar la reproducción",
  ],
  "Format": ["Formato", "Format", "Formato"],
  "Include references and highlights": [
    "Includi riferimenti ed evidenziazioni",
    "Inclou referències i ressaltats",
    "Incluir referencias y resaltados",
  ],
  "Separate numbered references from your notes.": [
    "Riferimenti numerati separati dal testo delle note.",
    "Referències numerades separades del text de les notes.",
    "Referencias numeradas separadas del texto de las notas.",
  ],
  "Include source text": [
    "Includi testo della fonte",
    "Inclou el text de la font",
    "Incluir texto de la fuente",
  ],
  "Exports current saved content. Source files and notes are preserved.": [
    "Esporta il contenuto attualmente salvato. File originali e note vengono conservati.",
    "Exporta el contingut desat actual. Es conserven els fitxers originals i les notes.",
    "Exporta el contenido guardado actual. Se conservan los archivos originales y las notas.",
  ],
  "Export": ["Esporta", "Exporta", "Exportar"],
  "Delete file and source notes?": [
    "Eliminare file e note della fonte?",
    "Vols eliminar el fitxer i les notes de la font?",
    "¿Eliminar archivo y notas de la fuente?",
  ],
  "Delete document?": [
    "Eliminare documento?",
    "Vols eliminar el document?",
    "¿Eliminar documento?",
  ],
  "This deletes the saved source, its original file, all linked notes, highlights and its notes notebook. This cannot be undone. Historical copies already attached to other writing documents remain in those documents.":
      [
        "Elimina la fonte salvata, il file originale, tutte le note collegate, le evidenziazioni e il quaderno della fonte. L’operazione non è annullabile. Le copie storiche già allegate ad altri documenti restano in quei documenti.",
        "Elimina la font desada, el fitxer original, totes les notes vinculades, els ressaltats i el quadern de la font. No es pot desfer. Les còpies històriques ja adjuntades a altres documents es conserven en aquells documents.",
        "Elimina la fuente guardada, el archivo original, todas las notas vinculadas, los resaltados y el cuaderno de la fuente. No se puede deshacer. Las copias históricas ya adjuntas a otros documentos se conservan en esos documentos.",
      ],
  "This deletes this writing document and its attachments. Source notes and other documents remain available. This cannot be undone.":
      [
        "Elimina questo documento e i suoi allegati. Le note dei testi e gli altri documenti restano disponibili. L’operazione non è annullabile.",
        "Elimina aquest document i els seus adjunts. Les notes dels textos i els altres documents continuen disponibles. No es pot desfer.",
        "Elimina este documento y sus adjuntos. Las notas de los textos y los demás documentos siguen disponibles. No se puede deshacer.",
      ],
  "Delete": ["Elimina", "Elimina", "Eliminar"],
  "Open note": ["Apri nota", "Obre la nota", "Abrir nota"],
  "Open {v0} notes": ["Apri {v0} note", "Obre {v0} notes", "Abrir {v0} notas"],
  "Bold": ["Grassetto", "Negreta", "Negrita"],
  "Italic": ["Corsivo", "Cursiva", "Cursiva"],
  "Strikethrough": ["Barrato", "Ratllat", "Tachado"],
  "Inline code": ["Codice in linea", "Codi en línia", "Código en línea"],
  "Heading": ["Titolo", "Encapçalament", "Encabezado"],
  "Bullet list": ["Elenco puntato", "Llista amb pics", "Lista con viñetas"],
  "Numbered list": ["Elenco numerato", "Llista numerada", "Lista numerada"],
  "Quote": ["Citazione", "Citació", "Cita"],
  "Write your note…": [
    "Scrivi la tua nota…",
    "Escriu la teva nota…",
    "Escribe tu nota…",
  ],
  "Undo": ["Annulla modifica", "Desfés", "Deshacer"],
  "Redo": ["Ripeti modifica", "Refés", "Rehacer"],
  "Your reading space": [
    "Il tuo spazio di lettura",
    "El teu espai de lectura",
    "Tu espacio de lectura",
  ],
  "Your library starts here": [
    "La tua biblioteca inizia qui",
    "La teva biblioteca comença aquí",
    "Tu biblioteca empieza aquí",
  ],
  "Save a link or import a PDF, EPUB, MOBI or text file.": [
    "Salva un link o importa un file PDF, EPUB, MOBI o di testo.",
    "Desa un enllaç o importa un fitxer PDF, EPUB, MOBI o de text.",
    "Guarda un enlace o importa un archivo PDF, EPUB, MOBI o de texto.",
  ],
  "Save a link": ["Salva un link", "Desa un enllaç", "Guardar un enlace"],
  "Import file": ["Importa file", "Importa un fitxer", "Importar archivo"],
  "Continue reading": [
    "Continua a leggere",
    "Continua llegint",
    "Seguir leyendo",
  ],
  "Source": ["Fonte", "Font", "Fuente"],
  "Resume reading": [
    "Riprendi lettura",
    "Reprèn la lectura",
    "Reanudar lectura",
  ],
  "Recently saved": [
    "Salvati di recente",
    "Desats recentment",
    "Guardados recientemente",
  ],
  "View library": ["Apri biblioteca", "Mostra la biblioteca", "Ver biblioteca"],
  "Recent documents": [
    "Documenti recenti",
    "Documents recents",
    "Documentos recientes",
  ],
  "Open documents": [
    "Apri documenti",
    "Obre els documents",
    "Abrir documentos",
  ],
  "Recent notes": ["Note recenti", "Notes recents", "Notas recientes"],
  "View all": ["Mostra tutte", "Mostra-les totes", "Ver todas"],
  "Empty note": ["Nota vuota", "Nota buida", "Nota vacía"],
  "No extracted text available.": [
    "Nessun testo estratto disponibile.",
    "No hi ha text extret disponible.",
    "No hay texto extraído disponible.",
  ],
  "Previous page": ["Pagina precedente", "Pàgina anterior", "Página anterior"],
  "Reading page {v0}": [
    "Pagina di lettura {v0}",
    "Pàgina de lectura {v0}",
    "Página de lectura {v0}",
  ],
  "Next page": ["Pagina successiva", "Pàgina següent", "Página siguiente"],
  "Delete note?": [
    "Eliminare nota?",
    "Vols eliminar la nota?",
    "¿Eliminar nota?",
  ],
  "This removes the note from your source, reading view and note lists. Documents that use it keep a historical copy. Unsaved changes to this note will be discarded.":
      [
        "Rimuove la nota dalla fonte, dalla vista di lettura e dagli elenchi. I documenti che la usano conservano una copia storica. Le modifiche non salvate alla nota verranno scartate.",
        "Elimina la nota de la font, la vista de lectura i les llistes. Els documents que la fan servir en conserven una còpia històrica. Es descartaran els canvis no desats de la nota.",
        "Elimina la nota de la fuente, la vista de lectura y las listas. Los documentos que la usan conservan una copia histórica. Se descartarán los cambios sin guardar de la nota.",
      ],
  "Text appearance": [
    "Aspetto del testo",
    "Aspecte del text",
    "Aspecto del texto",
  ],
  "Saved for all books in this workspace. Original PDF pages keep their own appearance.":
      [
        "Salvato per tutti i libri in questo spazio. Le pagine PDF originali mantengono il proprio aspetto.",
        "Desat per a tots els llibres d’aquest espai. Les pàgines PDF originals mantenen el seu aspecte.",
        "Guardado para todos los libros de este espacio. Las páginas PDF originales mantienen su aspecto.",
      ],
  "Text size": ["Dimensione del testo", "Mida del text", "Tamaño del texto"],
  "Font": ["Carattere", "Tipus de lletra", "Tipo de letra"],
  "Reading background": [
    "Sfondo di lettura",
    "Fons de lectura",
    "Fondo de lectura",
  ],
  "Loading text appearance…": [
    "Caricamento aspetto del testo…",
    "Carregant l’aspecte del text…",
    "Cargando el aspecto del texto…",
  ],
  "Saving text appearance…": [
    "Salvataggio aspetto del testo…",
    "Desant l’aspecte del text…",
    "Guardando el aspecto del texto…",
  ],
  "Retry": ["Riprova", "Torna-ho a provar", "Reintentar"],
  "Image unavailable offline": [
    "Immagine non disponibile offline",
    "Imatge no disponible sense connexió",
    "Imagen no disponible sin conexión",
  ],
  "Article image": [
    "Immagine dell’articolo",
    "Imatge de l’article",
    "Imagen del artículo",
  ],
  "See reference": [
    "Vedi riferimento",
    "Mostra la referència",
    "Ver referencia",
  ],
  "Source reference": [
    "Riferimento alla fonte",
    "Referència de la font",
    "Referencia de la fuente",
  ],
  "The original quotation is available in the linked source.": [
    "La citazione originale è disponibile nella fonte collegata.",
    "La citació original està disponible a la font vinculada.",
    "La cita original está disponible en la fuente vinculada.",
  ],
  "Open original": ["Apri originale", "Obre l’original", "Abrir original"],
  "Close reference": [
    "Chiudi riferimento",
    "Tanca la referència",
    "Cerrar referencia",
  ],
  "Word {v0} of {v1} · Section {v2}": [
    "Parola {v0} di {v1} · Sezione {v2}",
    "Paraula {v0} de {v1} · Secció {v2}",
    "Palabra {v0} de {v1} · Sección {v2}",
  ],
  "Previous word": [
    "Parola precedente",
    "Paraula anterior",
    "Palabra anterior",
  ],
  "Pause speed reading": [
    "Metti in pausa la lettura rapida",
    "Posa en pausa la lectura ràpida",
    "Pausar lectura rápida",
  ],
  "Start speed reading": [
    "Avvia lettura rapida",
    "Inicia la lectura ràpida",
    "Iniciar lectura rápida",
  ],
  "Next word": ["Parola successiva", "Paraula següent", "Palabra siguiente"],
  "{v0} words/min": [
    "{v0} parole/min",
    "{v0} paraules/min",
    "{v0} palabras/min",
  ],
  "Words per minute": [
    "Parole al minuto",
    "Paraules per minut",
    "Palabras por minuto",
  ],
  "Previous guided segment": [
    "Segmento guidato precedente",
    "Segment guiat anterior",
    "Segmento guiado anterior",
  ],
  "Pause guided reading": [
    "Metti in pausa la lettura guidata",
    "Posa en pausa la lectura guiada",
    "Pausar lectura guiada",
  ],
  "Start guided reading": [
    "Avvia lettura guidata",
    "Inicia la lectura guiada",
    "Iniciar lectura guiada",
  ],
  "Next guided segment": [
    "Segmento guidato successivo",
    "Segment guiat següent",
    "Segmento guiado siguiente",
  ],
  "Sentences": ["Frasi", "Frases", "Frases"],
  "Lines": ["Righe", "Línies", "Líneas"],
  "Guided words per minute": [
    "Parole al minuto nella lettura guidata",
    "Paraules per minut de la lectura guiada",
    "Palabras por minuto de lectura guiada",
  ],
  "New document title": [
    "Titolo del nuovo documento",
    "Títol del document nou",
    "Título del nuevo documento",
  ],
  "Adding…": ["Aggiunta…", "Afegint…", "Añadiendo…"],
  "Create document and add note": [
    "Crea documento e aggiungi nota",
    "Crea el document i afegeix-hi la nota",
    "Crear documento y añadir nota",
  ],
  "Close search": ["Chiudi ricerca", "Tanca la cerca", "Cerrar búsqueda"],
  "Search this text": [
    "Cerca in questo testo",
    "Cerca en aquest text",
    "Buscar en este texto",
  ],
  "Enter a word or phrase.": [
    "Inserisci una parola o frase.",
    "Introdueix una paraula o frase.",
    "Introduce una palabra o frase.",
  ],
  "No occurrences found.": [
    "Nessuna occorrenza trovata.",
    "No s’ha trobat cap coincidència.",
    "No se encontraron coincidencias.",
  ],
  "{v0} occurrence": [
    "{v0} occorrenza",
    "{v0} coincidència",
    "{v0} coincidencia",
  ],
  "{v0} occurrences": [
    "{v0} occorrenze",
    "{v0} coincidències",
    "{v0} coincidencias",
  ],
  "Article URL": ["URL dell’articolo", "URL de l’article", "URL del artículo"],
  "Collection (optional)": [
    "Raccolta (facoltativa)",
    "Col·lecció (opcional)",
    "Colección (opcional)",
  ],
  "Saved and processed on this device.": [
    "Salvato ed elaborato su questo dispositivo.",
    "Desat i processat en aquest dispositiu.",
    "Guardado y procesado en este dispositivo.",
  ],
  "Use at most 100 characters for the name.": [
    "Usa al massimo 100 caratteri per il nome.",
    "Utilitza com a màxim 100 caràcters per al nom.",
    "Usa como máximo 100 caracteres para el nombre.",
  ],
  "New collection": ["Nuova raccolta", "Col·lecció nova", "Nueva colección"],
  "Name": ["Nome", "Nom", "Nombre"],
  "Creating…": ["Creazione…", "Creant…", "Creando…"],
  "Create": ["Crea", "Crea", "Crear"],
  "The source is not available on this device.": [
    "La fonte non è disponibile su questo dispositivo.",
    "La font no està disponible en aquest dispositiu.",
    "La fuente no está disponible en este dispositivo.",
  ],
  "Edit document": [
    "Modifica documento",
    "Edita el document",
    "Editar documento",
  ],
  "Document title": [
    "Titolo del documento",
    "Títol del document",
    "Título del documento",
  ],
  "Changes update this note in every attached document.": [
    "Le modifiche aggiornano questa nota in tutti i documenti a cui è allegata.",
    "Els canvis actualitzen aquesta nota a tots els documents on està adjuntada.",
    "Los cambios actualizan esta nota en todos los documentos donde está adjunta.",
  ],
  "Document text": [
    "Testo del documento",
    "Text del document",
    "Texto del documento",
  ],
  "Note text": ["Testo della nota", "Text de la nota", "Texto de la nota"],
  "Duplicate as independent note": [
    "Duplica come nota indipendente",
    "Duplica com a nota independent",
    "Duplicar como nota independiente",
  ],
  "Independent copy created. You are editing the copy.": [
    "Copia indipendente creata. Stai modificando la copia.",
    "S’ha creat una còpia independent. Estàs editant la còpia.",
    "Copia independiente creada. Estás editando la copia.",
  ],
  "Historical copy — source note unavailable or ambiguous.": [
    "Copia storica — nota originale non disponibile o ambigua.",
    "Còpia històrica — nota original no disponible o ambigua.",
    "Copia histórica — nota original no disponible o ambigua.",
  ],
  "Duplicate for this document": [
    "Duplica per questo documento",
    "Duplica per a aquest document",
    "Duplicar para este documento",
  ],
  "Applies to all extracted reading text in this workspace. Repeated PDF page margins are detected automatically; original files stay unchanged.":
      [
        "Si applica a tutto il testo estratto in questo spazio. I margini ripetuti delle pagine PDF vengono rilevati automaticamente; i file originali restano invariati.",
        "S’aplica a tot el text extret d’aquest espai. Els marges repetits de les pàgines PDF es detecten automàticament; els fitxers originals no es modifiquen.",
        "Se aplica a todo el texto extraído de este espacio. Los márgenes repetidos de las páginas PDF se detectan automáticamente; los archivos originales no se modifican.",
      ],
  "Hide repeated headers": [
    "Nascondi intestazioni ripetute",
    "Amaga les capçaleres repetides",
    "Ocultar encabezados repetidos",
  ],
  "Hide repeated footers": [
    "Nascondi piè di pagina ripetuti",
    "Amaga els peus de pàgina repetits",
    "Ocultar pies de página repetidos",
  ],
  "Keep off to retain footer text and references.": [
    "Lascia disattivato per conservare testo e riferimenti a piè di pagina.",
    "Deixa-ho desactivat per conservar el text i les referències dels peus de pàgina.",
    "Déjalo desactivado para conservar el texto y las referencias de los pies de página.",
  ],
  "Requires repeated text at explicit page boundaries. Unique footnotes and documents without page boundaries are kept.":
      [
        "Richiede testo ripetuto ai confini espliciti delle pagine. Le note a piè di pagina uniche e i documenti senza confini di pagina vengono conservati.",
        "Requereix text repetit als límits explícits de pàgina. Es conserven les notes al peu úniques i els documents sense límits de pàgina.",
        "Requiere texto repetido en los límites explícitos de página. Se conservan las notas al pie únicas y los documentos sin límites de página.",
      ],
  "App language": ["Lingua dell’app", "Idioma de l’app", "Idioma de la app"],
  "Use phone language": [
    "Usa la lingua del telefono",
    "Utilitza l’idioma del telèfon",
    "Usar el idioma del teléfono",
  ],
  "Language changed for this session, but could not be saved.": [
    "Lingua cambiata per questa sessione, ma impossibile salvarla.",
    "S’ha canviat l’idioma per a aquesta sessió, però no s’ha pogut desar.",
    "El idioma cambió para esta sesión, pero no se pudo guardar.",
  ],
  "Book serif": ["Serif da lettura", "Serif de lectura", "Serif de lectura"],
  "Monospace": ["Monospaziato", "Monoespai", "Monoespaciado"],
  "Noto Sans": ["Noto Sans", "Noto Sans", "Noto Sans"],
  "App theme": ["Tema dell’app", "Tema de l’app", "Tema de la app"],
  "White": ["Bianco", "Blanc", "Blanco"],
  "Paper": ["Carta", "Paper", "Papel"],
  "Sepia": ["Seppia", "Sèpia", "Sepia"],
  "Sage": ["Salvia", "Sàlvia", "Salvia"],
  "Night": ["Notte", "Nit", "Noche"],
  "Could not receive the shared link.": [
    "Impossibile ricevere il link condiviso.",
    "No s’ha pogut rebre l’enllaç compartit.",
    "No se pudo recibir el enlace compartido.",
  ],
  "No web link was found in the shared content.": [
    "Nessun link web trovato nel contenuto condiviso.",
    "No s’ha trobat cap enllaç web al contingut compartit.",
    "No se encontró ningún enlace web en el contenido compartido.",
  ],
  "Could not receive initial share: {v0}": [
    "Impossibile ricevere la condivisione iniziale: {v0}",
    "No s’ha pogut rebre el contingut compartit inicial: {v0}",
    "No se pudo recibir el contenido compartido inicial: {v0}",
  ],
  "Could not read pending shares: {v0}": [
    "Impossibile leggere le condivisioni in attesa: {v0}",
    "No s’han pogut llegir els continguts compartits pendents: {v0}",
    "No se pudieron leer los contenidos compartidos pendientes: {v0}",
  ],
  "Could not retain shared link: {v0}": [
    "Impossibile conservare il link condiviso: {v0}",
    "No s’ha pogut conservar l’enllaç compartit: {v0}",
    "No se pudo conservar el enlace compartido: {v0}",
  ],
  "Could not prepare article: {v0}": [
    "Impossibile preparare l’articolo: {v0}",
    "No s’ha pogut preparar l’article: {v0}",
    "No se pudo preparar el artículo: {v0}",
  ],
  "Link is in your library.": [
    "Il link è nella tua biblioteca.",
    "L’enllaç és a la teva biblioteca.",
    "El enlace está en tu biblioteca.",
  ],
  "Link saved. Preparing article…": [
    "Link salvato. Preparazione articolo…",
    "Enllaç desat. Preparant l’article…",
    "Enlace guardado. Preparando el artículo…",
  ],
  "Could not save active reader: {v0}": [
    "Impossibile salvare la lettura attiva: {v0}",
    "No s’ha pogut desar la lectura activa: {v0}",
    "No se pudo guardar la lectura activa: {v0}",
  ],
  "Save a link or import a PDF to start reading.": [
    "Salva un link o importa un PDF per iniziare a leggere.",
    "Desa un enllaç o importa un PDF per començar a llegir.",
    "Guarda un enlace o importa un PDF para empezar a leer.",
  ],
  "Could not save theme: {v0}": [
    "Impossibile salvare il tema: {v0}",
    "No s’ha pogut desar el tema: {v0}",
    "No se pudo guardar el tema: {v0}",
  ],
  "Could not save reading position: {v0}": [
    "Impossibile salvare la posizione di lettura: {v0}",
    "No s’ha pogut desar la posició de lectura: {v0}",
    "No se pudo guardar la posición de lectura: {v0}",
  ],
  "Could not delete note: {v0}": [
    "Impossibile eliminare la nota: {v0}",
    "No s’ha pogut eliminar la nota: {v0}",
    "No se pudo eliminar la nota: {v0}",
  ],
  "Note save error: {v0}": [
    "Errore nel salvataggio della nota: {v0}",
    "Error en desar la nota: {v0}",
    "Error al guardar la nota: {v0}",
  ],
  "Could not delete source: {v0}": [
    "Impossibile eliminare la fonte: {v0}",
    "No s’ha pogut eliminar la font: {v0}",
    "No se pudo eliminar la fuente: {v0}",
  ],
  "Could not load reading settings: {v0}": [
    "Impossibile caricare le impostazioni di lettura: {v0}",
    "No s’ha pogut carregar la configuració de lectura: {v0}",
    "No se pudieron cargar los ajustes de lectura: {v0}",
  ],
  "Could not save reading settings: {v0}": [
    "Impossibile salvare le impostazioni di lettura: {v0}",
    "No s’ha pogut desar la configuració de lectura: {v0}",
    "No se pudieron guardar los ajustes de lectura: {v0}",
  ],
  "Could not save reading mode: {v0}": [
    "Impossibile salvare la modalità di lettura: {v0}",
    "No s’ha pogut desar el mode de lectura: {v0}",
    "No se pudo guardar el modo de lectura: {v0}",
  ],
  "Could not save guided reading speed: {v0}": [
    "Impossibile salvare la velocità di lettura guidata: {v0}",
    "No s’ha pogut desar la velocitat de lectura guiada: {v0}",
    "No se pudo guardar la velocidad de lectura guiada: {v0}",
  ],
  "Could not save guided reading mode: {v0}": [
    "Impossibile salvare la modalità di lettura guidata: {v0}",
    "No s’ha pogut desar el mode de lectura guiada: {v0}",
    "No se pudo guardar el modo de lectura guiada: {v0}",
  ],
  "Could not save reading speed: {v0}": [
    "Impossibile salvare la velocità di lettura: {v0}",
    "No s’ha pogut desar la velocitat de lectura: {v0}",
    "No se pudo guardar la velocidad de lectura: {v0}",
  ],
  "Export failed: {v0}": [
    "Esportazione non riuscita: {v0}",
    "L’exportació ha fallat: {v0}",
    "La exportación falló: {v0}",
  ],
  "Could not load text appearance.": [
    "Impossibile caricare l’aspetto del testo.",
    "No s’ha pogut carregar l’aspecte del text.",
    "No se pudo cargar el aspecto del texto.",
  ],
  "Could not save text appearance. Try again.": [
    "Impossibile salvare l’aspetto del testo. Riprova.",
    "No s’ha pogut desar l’aspecte del text. Torna-ho a provar.",
    "No se pudo guardar el aspecto del texto. Reintenta.",
  ],
  "Could not open this link.": [
    "Impossibile aprire questo link.",
    "No s’ha pogut obrir aquest enllaç.",
    "No se pudo abrir este enlace.",
  ],
  "Could not create collection: {v0}": [
    "Impossibile creare la raccolta: {v0}",
    "No s’ha pogut crear la col·lecció: {v0}",
    "No se pudo crear la colección: {v0}",
  ],
  "DOC (Word-compatible RTF)": [
    "DOC (RTF compatibile con Word)",
    "DOC (RTF compatible amb Word)",
    "DOC (RTF compatible con Word)",
  ],
  "All": ["Tutti", "Tots", "Todos"],
  "Unread": ["Da leggere", "Per llegir", "Sin leer"],
  "Reading": ["In lettura", "En lectura", "Leyendo"],
  "Completed": ["Completati", "Completats", "Completados"],
  "Archived": ["Archiviati", "Arxivats", "Archivados"],
  "Queued": ["In coda", "A la cua", "En cola"],
  "Processing": ["In elaborazione", "En procés", "Procesando"],
  "Ready": ["Pronto", "Preparat", "Listo"],
  "Failed": ["Non riuscito", "Ha fallat", "Fallido"],
  "Unsupported": ["Non supportato", "No admès", "No compatible"],
  "Partial": ["Parziale", "Parcial", "Parcial"],
  "Sources": ["Testi", "Textos", "Textos"],
  "Notes": ["Note", "Notes", "Notas"],
  "Highlights": ["Evidenziazioni", "Ressaltats", "Resaltados"],
  "Tags": ["Tag", "Etiquetes", "Etiquetas"],
  "Article": ["Articolo", "Article", "Artículo"],
  "Text": ["Testo", "Text", "Texto"],
  "PDF": ["PDF", "PDF", "PDF"],
  "EPUB": ["EPUB", "EPUB", "EPUB"],
  "Only HTTP and HTTPS article URLs are supported.": [
    "Sono supportati solo URL di articoli HTTP e HTTPS.",
    "Només s’admeten URL d’articles HTTP i HTTPS.",
    "Solo se admiten URL de artículos HTTP y HTTPS.",
  ],
  "Article download timed out.": [
    "Tempo scaduto per il download dell’articolo.",
    "S’ha esgotat el temps de baixada de l’article.",
    "Se agotó el tiempo de descarga del artículo.",
  ],
  "Too many redirects.": [
    "Troppi reindirizzamenti.",
    "Hi ha massa redireccions.",
    "Demasiadas redirecciones.",
  ],
  "Unsupported redirect.": [
    "Reindirizzamento non supportato.",
    "Redirecció no admesa.",
    "Redirección no compatible.",
  ],
  "The source could not be downloaded. Open the original website or retry.": [
    "Impossibile scaricare la fonte. Apri il sito originale o riprova.",
    "No s’ha pogut baixar la font. Obre el lloc web original o torna-ho a provar.",
    "No se pudo descargar la fuente. Abre el sitio web original o reintenta.",
  ],
  "This URL is not a readable HTML article.": [
    "Questo URL non è un articolo HTML leggibile.",
    "Aquest URL no és un article HTML llegible.",
    "Esta URL no es un artículo HTML legible.",
  ],
  "Article exceeds the 2 MiB download limit.": [
    "L’articolo supera il limite di download di 2 MiB.",
    "L’article supera el límit de baixada de 2 MiB.",
    "El artículo supera el límite de descarga de 2 MiB.",
  ],
  "No readable article content was found.": [
    "Nessun contenuto leggibile trovato nell’articolo.",
    "No s’ha trobat contingut llegible a l’article.",
    "No se encontró contenido legible en el artículo.",
  ],
  "No readable paragraphs were recovered.": [
    "Nessun paragrafo leggibile recuperato.",
    "No s’ha recuperat cap paràgraf llegible.",
    "No se recuperó ningún párrafo legible.",
  ],
  "Image exceeds capture limits.": [
    "L’immagine supera i limiti di acquisizione.",
    "La imatge supera els límits de captura.",
    "La imagen supera los límites de captura.",
  ],
  "Files must be at most 100 MiB.": [
    "I file non possono superare 100 MiB.",
    "Els fitxers no poden superar els 100 MiB.",
    "Los archivos no pueden superar los 100 MiB.",
  ],
  "The bundled PDF engine is unavailable.": [
    "Il motore PDF incluso non è disponibile.",
    "El motor PDF inclòs no està disponible.",
    "El motor PDF incluido no está disponible.",
  ],
  "Supported local documents are PDF, EPUB, MOBI, and UTF-8 TXT.": [
    "I documenti locali supportati sono PDF, EPUB, MOBI e TXT UTF-8.",
    "Els documents locals admesos són PDF, EPUB, MOBI i TXT UTF-8.",
    "Los documentos locales admitidos son PDF, EPUB, MOBI y TXT UTF-8.",
  ],
  "Unsupported local file type.": [
    "Tipo di file locale non supportato.",
    "Tipus de fitxer local no admès.",
    "Tipo de archivo local no compatible.",
  ],
  "This document changed. Your edit has not been saved.": [
    "Il documento è cambiato. La modifica non è stata salvata.",
    "El document ha canviat. No s’ha desat la teva modificació.",
    "El documento ha cambiado. Tu modificación no se ha guardado.",
  ],
  "Enter a valid HTTP or HTTPS URL": [
    "Inserisci un URL HTTP o HTTPS valido",
    "Introdueix un URL HTTP o HTTPS vàlid",
    "Introduce una URL HTTP o HTTPS válida",
  ],
  "Select a passage in this source.": [
    "Seleziona un passaggio in questa fonte.",
    "Selecciona un passatge d’aquesta font.",
    "Selecciona un pasaje de esta fuente.",
  ],
  "Selection does not match the source.": [
    "La selezione non corrisponde alla fonte.",
    "La selecció no coincideix amb la font.",
    "La selección no coincide con la fuente.",
  ],
  "Choose a document title up to 255 characters.": [
    "Scegli un titolo di documento fino a 255 caratteri.",
    "Tria un títol de document de fins a 255 caràcters.",
    "Elige un título de documento de hasta 255 caracteres.",
  ],
  "Note changed; reopen it before deleting.": [
    "La nota è cambiata; riaprila prima di eliminarla.",
    "La nota ha canviat; torna-la a obrir abans d’eliminar-la.",
    "La nota ha cambiado; vuelve a abrirla antes de eliminarla.",
  ],
  "This document changed. Your edit has not been saved; copy it before reopening.":
      [
        "Il documento è cambiato. La modifica non è stata salvata; copiala prima di riaprire.",
        "El document ha canviat. No s’ha desat la teva modificació; copia-la abans de tornar-lo a obrir.",
        "El documento ha cambiado. Tu modificación no se ha guardado; cópiala antes de volver a abrirlo.",
      ],
  "A note needs text.": [
    "La nota deve contenere del testo.",
    "La nota ha de contenir text.",
    "La nota debe contener texto.",
  ],
  "Title is too long.": [
    "Il titolo è troppo lungo.",
    "El títol és massa llarg.",
    "El título es demasiado largo.",
  ],
  "Document is too long.": [
    "Il documento è troppo lungo.",
    "El document és massa llarg.",
    "El documento es demasiado largo.",
  ],
  "Notes are edited by content only.": [
    "Le note si modificano solo nel contenuto.",
    "Les notes s’editen només pel contingut.",
    "Las notas se editan solo por su contenido.",
  ],
  "Choose a source note and a draft.": [
    "Scegli una nota della fonte e una bozza.",
    "Tria una nota de la font i un esborrany.",
    "Elige una nota de la fuente y un borrador.",
  ],
  "Draft changed; choose it again.": [
    "La bozza è cambiata; selezionala di nuovo.",
    "L’esborrany ha canviat; torna’l a triar.",
    "El borrador ha cambiado; vuelve a elegirlo.",
  ],
  "Source is unavailable.": [
    "La fonte non è disponibile.",
    "La font no està disponible.",
    "La fuente no está disponible.",
  ],
  "A note needs text up to 100000 characters.": [
    "La nota deve contenere testo, fino a 100000 caratteri.",
    "La nota ha de contenir text, fins a 100000 caràcters.",
    "La nota debe contener texto, hasta 100000 caracteres.",
  ],
  "Note changed; reopen it.": [
    "La nota è cambiata; riaprila.",
    "La nota ha canviat; torna-la a obrir.",
    "La nota ha cambiado; vuelve a abrirla.",
  ],
  "Choose a note.": ["Scegli una nota.", "Tria una nota.", "Elige una nota."],
  "Document changed; reopen it.": [
    "Il documento è cambiato; riaprilo.",
    "El document ha canviat; torna’l a obrir.",
    "El documento ha cambiado; vuelve a abrirlo.",
  ],
  "Attachment does not match the note.": [
    "L’allegato non corrisponde alla nota.",
    "L’adjunt no coincideix amb la nota.",
    "El adjunto no coincide con la nota.",
  ],
  "Source is no longer available.": [
    "La fonte non è più disponibile.",
    "La font ja no està disponible.",
    "La fuente ya no está disponible.",
  ],
  "Source changed; reopen it before deleting.": [
    "La fonte è cambiata; riaprila prima di eliminarla.",
    "La font ha canviat; torna-la a obrir abans d’eliminar-la.",
    "La fuente ha cambiado; vuelve a abrirla antes de eliminarla.",
  ],
  "This original file has not been saved on this device.": [
    "Il file originale non è stato salvato su questo dispositivo.",
    "El fitxer original no s’ha desat en aquest dispositiu.",
    "El archivo original no se ha guardado en este dispositivo.",
  ],
  "Invalid or damaged workspace backup.": [
    "Backup dello spazio non valido o danneggiato.",
    "Còpia de l’espai no vàlida o malmesa.",
    "Copia del espacio no válida o dañada.",
  ],
  "EPUB archive exceeds processing limits.": [
    "L’archivio EPUB supera i limiti di elaborazione.",
    "L’arxiu EPUB supera els límits de processament.",
    "El archivo EPUB supera los límites de procesamiento.",
  ],
  "Missing or oversized EPUB entry.": [
    "Elemento EPUB mancante o troppo grande.",
    "Falta una entrada EPUB o és massa gran.",
    "Falta una entrada EPUB o es demasiado grande.",
  ],
  "Encrypted or DRM-protected EPUBs are not supported.": [
    "Gli EPUB cifrati o protetti da DRM non sono supportati.",
    "No s’admeten EPUB xifrats o protegits amb DRM.",
    "No se admiten EPUB cifrados o protegidos con DRM.",
  ],
  "EPUB package is missing.": [
    "Pacchetto EPUB mancante.",
    "Falta el paquet EPUB.",
    "Falta el paquete EPUB.",
  ],
  "EPUB spine references a missing chapter.": [
    "L’indice EPUB fa riferimento a un capitolo mancante.",
    "L’índex EPUB fa referència a un capítol que falta.",
    "El índice EPUB hace referencia a un capítulo que falta.",
  ],
  "Invalid EPUB chapter path.": [
    "Percorso del capitolo EPUB non valido.",
    "Camí de capítol EPUB no vàlid.",
    "Ruta de capítulo EPUB no válida.",
  ],
  "EPUB contains too many chapters.": [
    "L’EPUB contiene troppi capitoli.",
    "L’EPUB conté massa capítols.",
    "El EPUB contiene demasiados capítulos.",
  ],
  "EPUB contains no readable chapters.": [
    "L’EPUB non contiene capitoli leggibili.",
    "L’EPUB no conté capítols llegibles.",
    "El EPUB no contiene capítulos legibles.",
  ],
  "The speech service could not process the request. Try again or check system speech settings.":
      [
        "Il servizio vocale non ha elaborato la richiesta. Riprova o controlla le impostazioni vocali di sistema.",
        "El servei de veu no ha pogut processar la sol·licitud. Torna-ho a provar o revisa la configuració de veu del sistema.",
        "El servicio de voz no pudo procesar la solicitud. Reintenta o revisa los ajustes de voz del sistema.",
      ],
  "The engine could not activate an installed voice for this language. Refresh voices or check system speech settings.":
      [
        "Il motore non riesce ad attivare una voce installata per questa lingua. Aggiorna le voci o controlla le impostazioni vocali di sistema.",
        "El motor no ha pogut activar una veu instal·lada per a aquest idioma. Actualitza les veus o revisa la configuració de veu del sistema.",
        "El motor no pudo activar una voz instalada para este idioma. Actualiza las voces o revisa los ajustes de voz del sistema.",
      ],
  "The speech engine reports that voice data is not ready. Check the voice download in system speech settings.":
      [
        "Il motore segnala che i dati della voce non sono pronti. Controlla il download nelle impostazioni vocali di sistema.",
        "El motor de veu indica que les dades de la veu no estan preparades. Comprova la baixada a la configuració de veu del sistema.",
        "El motor indica que los datos de voz no están listos. Comprueba la descarga en los ajustes de voz del sistema.",
      ],
  "Audio output failed. Check the speaker or headphones and try again.": [
    "Uscita audio non disponibile. Controlla altoparlante o cuffie e riprova.",
    "Ha fallat la sortida d’àudio. Comprova l’altaveu o els auriculars i torna-ho a provar.",
    "La salida de audio falló. Comprueba el altavoz o los auriculares y reintenta.",
  ],
  "Audio is currently unavailable to the reader. Stop other audio and try again.":
      [
        "L’audio non è disponibile per il lettore. Interrompi le altre riproduzioni e riprova.",
        "L’àudio no està disponible per al lector. Atura les altres reproduccions i torna-ho a provar.",
        "El audio no está disponible para el lector. Detén otras reproducciones y reintenta.",
      ],
  "The engine could not read this passage with the installed offline voices. Try another voice or check system speech settings.":
      [
        "Il motore non riesce a leggere questo passaggio con le voci offline installate. Prova un’altra voce o controlla le impostazioni vocali di sistema.",
        "El motor no ha pogut llegir aquest passatge amb les veus instal·lades sense connexió. Prova una altra veu o revisa la configuració de veu del sistema.",
        "El motor no pudo leer este pasaje con las voces instaladas sin conexión. Prueba otra voz o revisa los ajustes de voz del sistema.",
      ],
  "Reading stopped or could not start. Try another voice or check system speech settings.":
      [
        "La lettura si è interrotta o non è partita. Prova un’altra voce o controlla le impostazioni vocali di sistema.",
        "La lectura s’ha aturat o no ha pogut començar. Prova una altra veu o revisa la configuració de veu del sistema.",
        "La lectura se detuvo o no pudo comenzar. Prueba otra voz o revisa los ajustes de voz del sistema.",
      ],
  "Audio language · all reading and notes": [
    "Lingua audio · letture e note",
    "Idioma d’àudio · lectures i notes",
    "Idioma de audio · lecturas y notas",
  ],
  "Auto · detect language": [
    "Auto · rileva lingua",
    "Automàtic · detecta l’idioma",
    "Auto · detectar idioma",
  ],
  "Applies throughout the app. Reading voices and dictation packs are installed separately. Auto dictation depends on device support.":
      [
        "Si applica a tutta l’app. Le voci di lettura e i pacchetti di dettatura si installano separatamente. La dettatura automatica dipende dal dispositivo.",
        "S’aplica a tota l’app. Les veus de lectura i els paquets de dictat s’instal·len per separat. El dictat automàtic depèn del dispositiu.",
        "Se aplica a toda la app. Las voces de lectura y los paquetes de dictado se instalan por separado. El dictado automático depende del dispositivo.",
      ],
  "Detected language": [
    "Lingua rilevata",
    "Idioma detectat",
    "Idioma detectado",
  ],
  "Could not detect the text language locally. Choose an installed language below.":
      [
        "Impossibile rilevare la lingua localmente. Scegli una lingua installata.",
        "No s’ha pogut detectar l’idioma localment. Tria un idioma instal·lat a continuació.",
        "No se pudo detectar el idioma localmente. Elige un idioma instalado.",
      ],
  "Automatic dictation language is unavailable on this device. Choose an installed language in Audio language.":
      [
        "La lingua automatica di dettatura non è disponibile su questo dispositivo. Scegli una lingua installata in Lingua audio.",
        "El dictat automàtic no està disponible en aquest dispositiu. Tria un idioma instal·lat a Idioma d’àudio.",
        "El dictado automático no está disponible en este dispositivo. Elige un idioma instalado en Idioma de audio.",
      ],
  "System dictation settings": [
    "Impostazioni di dettatura del sistema",
    "Configuració de dictat del sistema",
    "Ajustes de dictado del sistema",
  ],
  "Accept": ["Accetta", "Accepta", "Aceptar"],
  "This device does not expose an on-device speech recognizer to apps. Installed reading voices are separate from dictation. You can still type a note.":
      [
        "Questo dispositivo non offre alle app un riconoscimento vocale locale. Le voci di lettura sono separate dalla dettatura. Puoi scrivere una nota.",
        "Aquest dispositiu no ofereix reconeixement de veu local a les apps. Les veus de lectura són independents del dictat. Pots escriure una nota.",
        "Este dispositivo no ofrece reconocimiento de voz local a las apps. Las voces de lectura son independientes del dictado. Puedes escribir una nota.",
      ],
  "Text note": ["Nota di testo", "Nota de text", "Nota de texto"],
  "Speak note": ["Detta nota", "Dicta una nota", "Dictar nota"],
  "Close note actions": [
    "Chiudi opzioni nota",
    "Tanca les opcions de nota",
    "Cerrar opciones de nota",
  ],
  "Note saved. You can edit it in your notes.": [
    "Nota salvata. Puoi modificarla nelle tue note.",
    "Nota desada. La pots editar a les teves notes.",
    "Nota guardada. Puedes editarla en tus notas.",
  ],
  "Recognition stays on this device and recordings are not saved. Review the text, then accept to save your note.":
      [
        "Il riconoscimento avviene sul dispositivo e le registrazioni non vengono salvate. Rivedi il testo e accetta per salvare la nota.",
        "El reconeixement es fa en aquest dispositiu i no es desen gravacions. Revisa el text i accepta per desar la nota.",
        "El reconocimiento es local y no se guardan grabaciones. Revisa el texto y acepta para guardar la nota.",
      ],
  "Recognized note text": [
    "Testo riconosciuto della nota",
    "Text reconegut de la nota",
    "Texto reconocido de la nota",
  ],
  "Tap Start dictation and speak.": [
    "Tocca Avvia dettatura e parla.",
    "Toca Inicia el dictat i parla.",
    "Pulsa Iniciar dictado y habla.",
  ],
  "Global audio language": [
    "Lingua impostata nelle Impostazioni",
    "Idioma d’àudio global",
    "Idioma configurado en Ajustes",
  ],
  "Could not save this note. Your transcription is kept here; try again or discard.":
      [
        "Impossibile salvare la nota. La trascrizione resta qui; riprova o scartala.",
        "No s’ha pogut desar la nota. La transcripció es conserva aquí; torna-ho a provar o descarta-la.",
        "No se pudo guardar la nota. La transcripción se conserva aquí; reintenta o descártala.",
      ],
  "Dictation language · all notes": [
    "Lingua di dettatura · tutte le note",
    "Idioma de dictat · totes les notes",
    "Idioma de dictado · todas las notas",
  ],
  "System speech settings": [
    "Impostazioni vocali di sistema",
    "Configuració de veu del sistema",
    "Ajustes de voz del sistema",
  ],
  "The recognizer reported that this language is unavailable offline. Its inventory may be incomplete; check system dictation settings or choose the language manually.":
      [
        "Il riconoscimento segnala questa lingua come non disponibile offline. L’elenco può essere incompleto: controlla le impostazioni di dettatura o scegli la lingua manualmente.",
        "El reconeixedor indica que aquest idioma no està disponible sense connexió. L’inventari pot ser incomplet; revisa la configuració de dictat o tria l’idioma manualment.",
        "El reconocedor indica que este idioma no está disponible sin conexión. Su inventario puede estar incompleto; revisa los ajustes de dictado o elige el idioma manualmente.",
      ],
  "Microphone permission was denied. Enable it in app settings to dictate. You can still type your note.":
      [
        "Accesso al microfono negato. Abilitalo nelle impostazioni dell’app per dettare. Puoi scrivere la nota.",
        "S’ha denegat l’accés al micròfon. Activa’l a la configuració de l’app per dictar. Pots escriure la nota.",
        "Se denegó el micrófono. Actívalo en los ajustes de la app para dictar. Puedes escribir la nota.",
      ],
  "The on-device recognizer does not support this language. You can still type your note.":
      [
        "Il riconoscimento sul dispositivo non supporta questa lingua. Puoi scrivere la nota.",
        "El reconeixedor local no admet aquest idioma. Pots escriure la nota.",
        "El reconocedor local no admite este idioma. Puedes escribir la nota.",
      ],
  "No speech was recognized. Check the microphone and try again, or type your note.":
      [
        "Nessuna voce riconosciuta. Controlla il microfono e riprova oppure scrivi la nota.",
        "No s’ha reconegut cap veu. Comprova el micròfon i torna-ho a provar o escriu la nota.",
        "No se reconoció voz. Comprueba el micrófono y reintenta o escribe la nota.",
      ],
  "The microphone or recognizer is busy. Stop other recording apps and try again.":
      [
        "Microfono o riconoscimento occupato. Chiudi altre app di registrazione e riprova.",
        "El micròfon o el reconeixedor està ocupat. Tanca les altres apps de gravació i torna-ho a provar.",
        "El micrófono o reconocedor está ocupado. Cierra otras apps de grabación y reintenta.",
      ],
  "The microphone could not start. Check microphone access and try again.": [
    "Impossibile avviare il microfono. Controlla i permessi e riprova.",
    "No s’ha pogut iniciar el micròfon. Comprova els permisos i torna-ho a provar.",
    "No se pudo iniciar el micrófono. Comprueba los permisos y reintenta.",
  ],
  "Listen offline": [
    "Ascolta offline",
    "Escolta sense connexió",
    "Escuchar sin conexión",
  ],
  "Installed offline voice": [
    "Voce offline installata",
    "Veu instal·lada sense connexió",
    "Voz instalada sin conexión",
  ],
  "Speech language": ["Lingua della voce", "Idioma de veu", "Idioma de voz"],
  "Play": ["Riproduci", "Reprodueix", "Reproducir"],
  "Pause": ["Pausa", "Pausa", "Pausar"],
  "Resume": ["Riprendi", "Reprèn", "Continuar"],
  "Stop": ["Interrompi", "Atura", "Detener"],
  "Previous sentence": ["Frase precedente", "Frase anterior", "Frase anterior"],
  "Next sentence": ["Frase successiva", "Frase següent", "Frase siguiente"],
  "Follow passage": [
    "Segui il passaggio",
    "Segueix el passatge",
    "Seguir el pasaje",
  ],
  "Speed": ["Velocità", "Velocitat", "Velocidad"],
  "Sleep timer": ["Timer di spegnimento", "Temporitzador", "Temporizador"],
  "Off": ["Disattivato", "Desactivat", "Desactivado"],
  "minutes": ["minuti", "minuts", "minutos"],
  "Close player": [
    "Chiudi lettore audio",
    "Tanca el reproductor",
    "Cerrar reproductor",
  ],
  "Checking installed voices…": [
    "Ricerca delle voci installate…",
    "Comprovant les veus instal·lades…",
    "Buscando voces instaladas…",
  ],
  "The speech engine did not expose an offline voice for this language.": [
    "Il motore non ha segnalato una voce offline per questa lingua.",
    "El motor no ha indicat cap veu sense connexió per a aquest idioma.",
    "El motor no ha indicado ninguna voz sin conexión para este idioma.",
  ],
  "No readable extracted text. Original files are preserved.": [
    "Nessun testo estratto leggibile. I file originali sono conservati.",
    "No hi ha text extret llegible. Es conserven els fitxers originals.",
    "No hay texto extraído legible. Se conservan los archivos originales.",
  ],
  "Try again": ["Riprova", "Torna-ho a provar", "Reintentar"],
  "Dictate note": ["Detta nota", "Dicta una nota", "Dictar nota"],
  "Recognition stays on this device. Recordings are not saved. Only text you confirm enters the editor; save your note separately.":
      [
        "Il riconoscimento avviene sul dispositivo. Le registrazioni non vengono salvate. Solo il testo confermato entra nell’editor; salva la nota separatamente.",
        "El reconeixement es fa en aquest dispositiu. No es desen gravacions. Només s’insereix a l’editor el text que confirmis; desa la nota per separat.",
        "El reconocimiento se realiza en este dispositivo. No se guardan grabaciones. Solo el texto que confirmes se inserta en el editor; guarda la nota por separado.",
      ],
  "Start dictation": ["Avvia dettatura", "Inicia el dictat", "Iniciar dictado"],
  "Finish dictation": [
    "Termina dettatura",
    "Finalitza el dictat",
    "Finalizar dictado",
  ],
  "Insert text": ["Inserisci testo", "Insereix el text", "Insertar texto"],
  "On-device recognition is unavailable for this language or microphone access was denied. You can still type your note.":
      [
        "Riconoscimento locale non disponibile per questa lingua oppure accesso al microfono negato. Puoi scrivere la nota.",
        "El reconeixement local no està disponible per a aquest idioma o s’ha denegat el micròfon. Pots escriure la nota.",
        "El reconocimiento local no está disponible para este idioma o se denegó el micrófono. Puedes escribir la nota.",
      ],
  "Review and edit transcript": [
    "Rivedi e modifica la trascrizione",
    "Revisa i edita la transcripció",
    "Revisar y editar transcripción",
  ],
  "Listening…": ["In ascolto…", "Escoltant…", "Escuchando…"],
  "Preparing microphone… Wait before speaking.": [
    "Preparazione microfono… Attendi prima di parlare.",
    "Preparant el micròfon… Espera abans de parlar.",
    "Preparando el micrófono… Espera antes de hablar.",
  ],
  "Start dictation, then wait for Listening before speaking.": [
    "Avvia la dettatura e attendi In ascolto prima di parlare.",
    "Inicia el dictat i espera Escoltant abans de parlar.",
    "Inicia el dictado y espera Escuchando antes de hablar.",
  ],
  "Finishing…": ["Completamento…", "Finalitzant…", "Finalizando…"],
  "Speech stopped or is unavailable. You can keep editing your text.": [
    "Voce interrotta o non disponibile. Puoi continuare a modificare il testo.",
    "La veu s’ha aturat o no està disponible. Pots continuar editant el text.",
    "La voz se detuvo o no está disponible. Puedes seguir editando el texto.",
  ],
  "Listening position could not be saved.": [
    "Impossibile salvare la posizione di ascolto.",
    "No s’ha pogut desar la posició d’escolta.",
    "No se pudo guardar la posición de escucha.",
  ],
  "Choose another language": [
    "Scegli un’altra lingua",
    "Tria un altre idioma",
    "Elegir otro idioma",
  ],
  "Use a language even if the system inventory omits it. This choice does not confirm that an offline voice or dictation model is installed.":
      [
        "Usa una lingua anche se manca nell’elenco del sistema. La scelta non conferma che la voce o il modello di dettatura siano installati.",
        "Utilitza un idioma encara que no aparegui a l’inventari del sistema. Aquesta selecció no confirma que la veu o el model de dictat estiguin instal·lats.",
        "Usa un idioma aunque el inventario del sistema lo omita. Esta selección no confirma que su voz o modelo de dictado esté instalado.",
      ],
  "Language code": ["Codice lingua", "Codi d’idioma", "Código de idioma"],
  "Check detected voices": [
    "Controlla voci rilevate",
    "Comprova les veus detectades",
    "Comprobar voces detectadas",
  ],
  "Voice details are unavailable on this device.": [
    "I dettagli delle voci non sono disponibili su questo dispositivo.",
    "Els detalls de les veus no estan disponibles en aquest dispositiu.",
    "Los detalles de las voces no están disponibles en este dispositivo.",
  ],
  "A quiet moment to read.\nAa · àèìòù · 0123456789": [
    "Un momento tranquillo per leggere.\nAa · àèìòù · 0123456789",
    "Un moment de calma per llegir.\nAa · àèìòù · 0123456789",
    "Un momento de calma para leer.\nAa · àèìòù · 0123456789",
  ],
  "{v0}\nSaved edits remain in your outbox.": [
    "{v0}\nLe modifiche salvate restano nella coda locale.",
    "{v0}\nEls canvis desats es conserven a la cua local.",
    "{v0}\nLos cambios guardados se conservan en la cola local.",
  ],
  "Backup exceeds the 256 MiB limit.": [
    "Il backup supera il limite di 256 MiB.",
    "La còpia supera el límit de 256 MiB.",
    "La copia supera el límite de 256 MiB.",
  ],
  "Too many backup entries.": [
    "Il backup contiene troppi elementi.",
    "La còpia conté massa entrades.",
    "La copia contiene demasiadas entradas.",
  ],
  "Invalid backup entries or size.": [
    "Elementi o dimensione del backup non validi.",
    "Entrades o mida de la còpia no vàlides.",
    "Entradas o tamaño de la copia no válidos.",
  ],
  "Missing workspace.json.": [
    "Manca workspace.json.",
    "Falta workspace.json.",
    "Falta workspace.json.",
  ],
  "Damaged backup entry.": [
    "Elemento del backup danneggiato.",
    "Entrada de la còpia malmesa.",
    "Entrada de la copia dañada.",
  ],
  "Invalid backup table columns.": [
    "Colonne delle tabelle del backup non valide.",
    "Columnes de les taules de la còpia no vàlides.",
    "Columnas de las tablas de la copia no válidas.",
  ],
  "Invalid backup preferences.": [
    "Preferenze del backup non valide.",
    "Preferències de la còpia no vàlides.",
    "Preferencias de la copia no válidas.",
  ],
  "Invalid theme.": ["Tema non valido.", "Tema no vàlid.", "Tema no válido."],
  "Invalid audio language.": [
    "Lingua audio non valida.",
    "Idioma d’àudio no vàlid.",
    "Idioma de audio no válido.",
  ],
  "Unsupported backup version.": [
    "Versione del backup non supportata. Aggiorna l’app.",
    "Versió de còpia no admesa. Actualitza l’app.",
    "Versión de copia no compatible. Actualiza la app.",
  ],
  "Invalid or duplicate record.": [
    "Record non valido o duplicato.",
    "Registre no vàlid o duplicat.",
    "Registro no válido o duplicado.",
  ],
  "Record identity mismatch.": [
    "L’identità del record non corrisponde.",
    "La identitat del registre no coincideix.",
    "La identidad del registro no coincide.",
  ],
  "Invalid original file.": [
    "File originale non valido.",
    "Fitxer original no vàlid.",
    "Archivo original no válido.",
  ],
  "Original file checksum mismatch.": [
    "La verifica di integrità del file originale non corrisponde.",
    "La verificació d’integritat del fitxer original no coincideix.",
    "La verificación de integridad del archivo original no coincide.",
  ],
  "Missing original files.": [
    "File originali mancanti.",
    "Falten fitxers originals.",
    "Faltan archivos originales.",
  ],
  "Missing original file.": [
    "File originale mancante.",
    "Falta el fitxer original.",
    "Falta el archivo original.",
  ],
  "Restore requires a new, empty workspace.": [
    "Il ripristino richiede uno spazio nuovo e vuoto.",
    "La restauració requereix un espai nou i buit.",
    "La restauración requiere un espacio nuevo y vacío.",
  ],
  "The exported document is empty": [
    "Il documento esportato è vuoto",
    "El document exportat és buit",
    "El documento exportado está vacío",
  ],
};

/// English presentation overrides retain stable literal lookup keys.
const englishMessages = <String, String>{
  'Sources': 'Texts',
  'Source notebooks': 'Text notebooks',
  'Search downloaded sources and notes': 'Search downloaded texts and notes',
  'All saved sources': 'All saved texts',
  'External sources cannot have passage anchors.':
      'Texts without files cannot have passage anchors.',
  'Capture an idea, then add it to a document alongside your other sources.':
      'Capture an idea, then add it to a document alongside your other texts.',
  'This deletes this writing document and its attachments. Source notes and other documents remain available. This cannot be undone.': 'This deletes this writing document and its attachments. Notes from texts and other documents remain available. This cannot be undone.',
};
