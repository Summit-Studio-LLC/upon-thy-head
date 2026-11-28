# Upon Thy Head: every English string and its Spanish

For a native speaker to read. The app shows Spanish when the phone's first language is any Spanish,
English otherwise. The Spanish aims at plain, warm, reverent Latin American Spanish as used in the
United States, addressing the person as "tú". Names, titles, tags and the blessing's own words are
never translated.

**★ marks the ones I most want checked.** The note says why. Where a string has a number or a name
in it, an example is shown; each Spanish sentence is written whole (never pieced together from the
English order).

The source of truth is `app/lib/strings.dart` (class `Words` for English, `_Spanish` for Spanish).
Change a wording there; this file is a copy for reading.

## The most important questions

1. (Settled 2026-11-16: Noah left it to Claude, who chose **"Configuración"**.) The app's own
   Settings page, its "more" button and every place the app names Settings now say
   "Configuración", the word Latin American iOS uses for the iPhone's Settings app, so the app uses
   one word. ("Ajustes" is Spain's iOS.)
2. ★ **"Pulir" for "polish".** "Pulir las palabras", "Pulidas para leer", "Usar pulidas". Natural
   for text ("pulir un texto"), but a speaker may prefer "Corregir", "Limpiar" or "Afinar".
3. ★ **"Muletilla" for "filler".** "Muletilla" is the everyday word for "um", "este", "o sea". It
   can also mean a pet phrase, which is not quite "um".
4. ★ **Times of day.** Midnight to 5:59 is "de la madrugada", morning is 6:00–11:59
   ("de la mañana"), afternoon 12:00–6:59 pm ("de la tarde"), night 7:00–11:59 pm ("de la noche").
   English uses evening 5–9 pm; Spanish has no common "evening" word, so 7 pm onwards is
   "de la noche". One o'clock takes "a la" ("a la 1:15"), others "a las".
5. ★ **Months shortened:** "ene, feb, mar, abr, may, jun, jul, ago, sept, oct, nov, dic", with no
   full stop, as in "15 nov 2026". September as "sept" (US and Mexican usage) or "sep"?
6. ★ **The reading page's last line** (also open question 6 in decisions): "Su luz guarda su lugar
   en el tiempo, en el anillo del cielo que está en lo alto." The English is a placeholder too.
7. ★ **"Mantén presionado para descartar"** under the ring is long. "Mantén presionado" is iOS's
   own Latin American wording. "Mantén para descartar" would be shorter but less natural.

## Home

| English | Spanish | Note |
|---|---|---|
| For me | Para mí | |
| Show as a list | Ver como lista | VoiceOver |
| Show as a sky | Ver como cielo | VoiceOver |
| Read this blessing | Leer esta bendición | VoiceOver |
| Earlier blessing / Later blessing | Bendición anterior / Bendición siguiente | VoiceOver, the arrows |
| New blessing | Nueva bendición | |
| From Dad | De Dad | |
| When a blessing is recorded, a light appears here. | Cuando se grabe una bendición, una luz aparecerá aquí. | |
| No blessings yet | Todavía no hay bendiciones | |
| One blessing since June 2024 | Una bendición desde junio de 2024 | Counts are in words up to twelve |
| Five blessings since June 2024 | Cinco bendiciones desde junio de 2024 | |
| 21 blessings since June 2024 | 21 bendiciones desde junio de 2024 | |
| 1 to review / 3 to review | 1 por revisar / 3 por revisar | The gold badge |
| One blessing to review. Opens it. | Una bendición por revisar. Ábrela. | ★ VoiceOver. The English describes what happens, the Spanish asks the person to do it. "La abre" sounded wrong. |
| 3 blessings to review. Opens the oldest. | 3 bendiciones por revisar. Abre la más antigua. | VoiceOver |
| Not reviewed | Sin revisar | Under a draft in the list |
| Blessing | Bendición | The title of a blessing nobody has named yet. A draft made in English shows "Bendición" on a Spanish phone, and the reverse. A title someone typed is never changed. |

## Search

| English | Spanish | Note |
|---|---|---|
| Search blessings | Buscar bendiciones | Search button and field |
| Clear search | Borrar búsqueda | Screen reader |
| Type to search | Escribe para buscar | Empty field |
| No matches | Sin coincidencias | ★ Check whether “No se encontraron coincidencias” sounds more natural in a short empty state. |
| Search is unavailable | No se puede buscar | |
| Hide 3 matches / Show 3 matches | Ocultar 3 coincidencias / Mostrar 3 coincidencias | Screen reader |

## Dates and times

| English | Spanish |
|---|---|
| Sunday, November 15, 2026 | domingo, 15 de noviembre de 2026 |
| Nov 15, 2026 (sky labels) | 15 nov 2026 |
| Nov 15 (list) | 15 nov |
| 9:40 in the morning | 9:40 de la mañana |
| 1:15 in the afternoon | 1:15 de la tarde |
| 10:23 at night | 10:23 de la noche |
| Tuesday, March 3, 9:40 in the morning (after Amen) | martes, 3 de marzo, 9:40 de la mañana |

Weekdays and months are lowercase, as Spanish writes them, even at the start of a line. ★ Is that
right at the start of a line on its own?

## Recording

| English | Spanish | Note |
|---|---|---|
| Close | Cerrar | |
| Begin | Comenzar | |
| Begin. Nothing is recorded until you press | Comenzar. No se graba nada hasta que lo presiones | VoiceOver |
| Nothing is recorded until you press. | No se graba nada hasta que lo presiones. | |
| Language of the blessing: Español | Idioma de la bendición: Español | VoiceOver. Language names are always in their own language. |
| Listening | Escuchando | |
| Paused | En pausa | During a call |
| Discard | Descartar | |
| Amen | Amén | |
| Hold to discard | Mantén presionado para descartar | ★ length (see question 7) |
| Hold to finish | Mantén presionado para terminar | |
| Discard. Hold to discard this recording | Descartar. Mantén presionado para descartar esta grabación | VoiceOver |
| Amen. Hold to finish | Amén. Mantén presionado para terminar | VoiceOver |
| Discard this recording? | ¿Descartar esta grabación? | |
| Nothing from it will be kept. It keeps listening while you decide. | No se guardará nada de ella. Sigue escuchando mientras decides. | ★ "Sigue escuchando" could be read as an order to the person ("keep listening!"). The app is the one listening. Perhaps "La app sigue escuchando mientras decides." |
| Keep listening | Seguir escuchando | |
| The microphone and speech recognition are turned off for Upon Thy Head. | El micrófono y el reconocimiento de voz están desactivados para Upon Thy Head. | |
| The microphone is turned off for Upon Thy Head. | El micrófono está desactivado para Upon Thy Head. | |
| Speech recognition is turned off for Upon Thy Head. | El reconocimiento de voz está desactivado para Upon Thy Head. | |
| Open Settings | Abrir Configuración | ★ question 1 |

## After Amen

| English | Spanish |
|---|---|
| Writing the words… | Escribiendo las palabras… |
| The words are kept | Las palabras están guardadas |
| The recording stays on this phone until you have reviewed the words. Then it is erased. | La grabación se queda en este teléfono hasta que hayas revisado las palabras. Después se borra. |
| No words were heard | No se oyeron palabras |
| The recording is kept | La grabación está guardada |
| Unlock to see it. (under it, after Amen while locked) | Desbloquea para verla. |
| The words could not be written on this phone yet. The recording stays here until they can be. | Todavía no se pudieron escribir las palabras en este teléfono. La grabación se queda aquí hasta que se pueda. |
| The words could not be written this time. The recording stays on this phone. | Esta vez no se pudieron escribir las palabras. La grabación se queda en este teléfono. |
| Review now | Revisar ahora |
| Save for later | Guardar para después |

"Escribir las palabras" stands for the phone turning speech into text. ★ "Transcribir" is more
exact but more technical; the English avoids "transcribe" on purpose.

## A recording kept when the app closed

| English | Spanish |
|---|---|
| A recording was kept | Se guardó una grabación |
| Two recordings were kept | Se guardaron dos grabaciones |
| The app closed while a blessing was being recorded on Sunday, November 15, 10:23 at night. What had been recorded is saved. | La app se cerró mientras se grababa una bendición el domingo 15 de noviembre, a las 10:23 de la noche. Lo que se había grabado está guardado. |
| The app closed while two blessings were being recorded. What had been recorded is saved. | La app se cerró mientras se grababan dos bendiciones. Lo que se había grabado está guardado. |
| Review now / Later | Revisar ahora / Más tarde |

## Review page

| English | Spanish | Note |
|---|---|---|
| Review / Review this blessing | Revisar / Revisar esta bendición | |
| Not yet reviewed. The recording stays on this phone until you finish. | Todavía sin revisar. La grabación se queda en este teléfono hasta que termines. | |
| Back. Everything typed is kept | Atrás. Todo lo que escribiste se guarda | VoiceOver |
| Done | Listo | iOS's own word for Done |
| Blessing (title placeholder) | Bendición | |
| Title | Título | |
| From / For | De / Para | Field labels |
| From: who gave the blessing | De: quién dio la bendición | VoiceOver |
| For: who it was given to | Para: a quién se le dio | VoiceOver |
| Name | Nombre | Placeholder |
| Tags | Etiquetas | |
| Add a tag | Agregar una etiqueta | "Agregar" (Latin America), not "añadir" (Spain) |
| Remove tag Healing / Add tag Healing | Quitar la etiqueta Healing / Agregar la etiqueta Healing | VoiceOver; tags are never translated |
| Play the recording / Pause | Reproducir la grabación / Pausar | VoiceOver |
| Back ten seconds | Retroceder diez segundos | VoiceOver |
| 0:12 of 1:04 | 0:12 de 1:04 | VoiceOver |
| The words | Las palabras | |
| The words could not be written on this phone. Listen to the recording and type them here. | No se pudieron escribir las palabras en este teléfono. Escucha la grabación y escríbelas aquí. | |
| No words were heard. Listen to the recording and type them here. | No se oyeron palabras. Escucha la grabación y escríbelas aquí. | |
| Type the words | Escribe las palabras | Placeholder |
| Finished reviewing? | ¿Terminaste de revisar? | |
| The recording will be erased from this phone. The words stay. | La grabación se borrará de este teléfono. Las palabras se quedan. | |
| Finish / Not yet | Terminar / Todavía no | |

## Polish and the changes screen

| English | Spanish | Note |
|---|---|---|
| Polish the words | Pulir las palabras | ★ question 2 |
| Leaves out filler sounds and stumbled-over words. Every change can be undone. | Quita las muletillas y las palabras repetidas sin querer. Cada cambio se puede deshacer. | ★ "stumbled-over words" became "words repeated by mistake", which is what polish actually finds |
| Nothing to polish. | No hay nada que pulir. | |
| The spoken words | Las palabras dichas | |
| Polished for reading | Pulidas para leer | ★ |
| 1 change / 4 changes | 1 cambio / 4 cambios | |
| 1 of 2 kept / 3 of 4 kept | Se conserva 1 de 2 / Se conservan 3 de 4 | ★ Written as a sentence so singular and plural agree |
| Original words | Palabras originales | |
| Restore all | Restaurar todo | |
| Use polished | Usar pulidas | ★ short for "usar las palabras pulidas" |
| Restore original | Restaurar original | |
| Next | Siguiente | |
| Original / Polished | Original / Pulido | Sheet labels. ★ "Pulido" (el texto) next to "Pulidas" (las palabras) elsewhere. |
| Left out | Omitido | Where a change removes words |
| Previous change / Next change | Cambio anterior / Cambio siguiente | VoiceOver |
| 2 of 5 | 2 de 5 | |
| Light / Moderate / Heavy change | Cambio leve / Cambio moderado / Cambio grande | ★ "grande" or "importante" |
| Filler removed | Muletilla quitada | ★ question 3 |
| Repeated word removed | Palabra repetida quitada | |
| Reworded | Reformulado | |
| Grammar corrected | Gramática corregida | |
| Punctuation | Puntuación | |
| Light change. Filler removed. Original: um. Polished: Left out. Polished words in use. | Cambio leve. Muletilla quitada. Original: um. Pulido: Omitido. Se usan las palabras pulidas. | VoiceOver |
| … Original words restored. | … Se restauraron las palabras originales. | VoiceOver |
| Polished from the spoken words, with 5 small changes. The original is kept beside it. | Pulidas a partir de las palabras dichas, con 5 pequeños cambios. Las originales se guardan junto a ellas. | Reading page |
| Review changes | Revisar los cambios | |

## Reading page

| English | Spanish | Note |
|---|---|---|
| Back to the sky | Volver al cielo | |
| Edit | Editar | |
| A blessing from Dad | Una bendición de Dad | Names never translated |
| For Emma | Para Emma | |
| The words as they were spoken. | Las palabras tal como se dijeron. | |
| No words have been kept for this blessing yet. | Todavía no se han guardado palabras para esta bendición. | |
| Its light keeps its place in time on the ring of sky overhead. | Su luz guarda su lugar en el tiempo, en el anillo del cielo que está en lo alto. | ★ question 6 |
| Its light keeps the place in the sky that was straight overhead at 1:15 in the afternoon, behind the daylight. | Su luz guarda el lugar del cielo que estaba justo encima a la 1:15 de la tarde, detrás de la luz del día. | Not shown at present (the ring placement is used) |
| Edit this blessing / Title / From / Save / Cancel | Editar esta bendición / Título / De / Guardar / Cancelar | |

## Deleting

| English | Spanish |
|---|---|
| Delete this blessing | Eliminar esta bendición |
| Delete this blessing? | ¿Eliminar esta bendición? |
| Its words will be removed from this phone. This cannot be undone. | Sus palabras se quitarán de este teléfono. Esto no se puede deshacer. |
| Delete / Keep | Eliminar / Conservar |

## The app lock

| English | Spanish | Note |
|---|---|---|
| Locked | Bloqueado | "Para mí · Bloqueado" |
| Unlock | Desbloquear | |
| Unlock your blessings | Desbloquea tus bendiciones | Shown by iOS under the passcode question |
| Turn off the app lock | Desactivar el bloqueo de la app | Shown by iOS |

## Settings

| English | Spanish | Note |
|---|---|---|
| Settings | Configuración | Settled (question 1) |
| Back to the sky | Volver al cielo | |
| App lock | Bloqueo de la app | |
| Asks for Face ID when you open the app. Recording never waits for it. | Pide Face ID al abrir la app. Para grabar nunca hace falta. | ★ The second sentence is reworded ("it is never needed to record"). The literal one ("La grabación nunca lo espera") read oddly. |
| Asks for your passcode when you open the app. … | Pide tu código al abrir la app. … | "código" is iOS's Latin American word for passcode |
| Set a passcode on this iPhone to lock your blessings. | Configura un código en este iPhone para bloquear tus bendiciones. | |
| Language for recording | Idioma para grabar | |
| The language new recordings start in. Choosing one on the Begin screen changes it here too. | El idioma en que empiezan las grabaciones nuevas. Si eliges uno en la pantalla Comenzar, también cambia aquí. | |
| Same as this iPhone | Igual que este iPhone | |
| Where blessings are given | Dónde se dan las bendiciones | ★ "se dan" for blessings given: Church usage might prefer another verb |
| Near Salt Lake Temple | Cerca del Templo de Salt Lake | The Church's Spanish name for the temple |
| Near 40.8° N, 111.9° W | Cerca de 40.8° N, 111.9° O | West is O (oeste); decimal point as in the US and Mexico |
| Decides which ring of sky the lights sit on. Only a rough place is kept. | Decide en qué anillo del cielo quedan las luces. Solo se guarda un lugar aproximado. | |
| Use my location | Usar mi ubicación | |
| About | Acerca de | |
| Your words stay on this iPhone. Nothing leaves it unless you share it. | Tus palabras se quedan en este iPhone. Nada sale de él a menos que lo compartas. | |
| Version 0.1.0 | Versión 0.1.0 | |

## Entering a past blessing (added 2026-11-18)

| English | Spanish | Note |
|---|---|---|
| Enter a past blessing (the line at the foot of the recording start) | Anotar una bendición pasada | ★ "Anotar" (to write down) rather than "Ingresar" (data entry) or "Introducir" (Spain). Matches the honesty line's "Anotada". |
| Type or paste the words of a blessing written down (its VoiceOver hint) | Escribe o pega las palabras de una bendición que tienes por escrito | ★ Says "that you have in writing"; the English is shorter. |
| Given (the first row of the entry page) | Fecha | ★ "Dada" alone reads oddly as a label, so the row is named "Date". |
| When was it given? | ¿Cuándo se dio? | ★ Or "¿Cuándo la recibiste?" (when did you receive it), which is warmer but assumes the reader is the one blessed. |
| Opens the date (hint) | Abre la fecha | |
| Type the words here, or paste them in one go. | Escribe aquí las palabras, o pégalas de una vez. | |
| Paste | Pegar | iOS's own word. |
| Puts in the words you copied (hint) | Pone las palabras que copiaste | ★ "Pone" is plain; "Inserta" is more technical. |
| Full date / Month and year / Year only | Fecha exacta / Mes y año / Solo el año | ★ "Fecha exacta" (exact date) for "Full date"; "Fecha completa" is the literal one. |
| Month / Day / Year (the wheels, for VoiceOver) | Mes / Día / Año | The Spanish wheels run día, mes, año. |
| Only the month is known. Its light sits at mid-August 1998. | Solo se sabe el mes. Su luz se sitúa a mediados de agosto de 1998. | ★ "Se sitúa" for "sits"; "está" is plainer. |
| Only the year is known. Its light sits at mid-1998. | Solo se sabe el año. Su luz se sitúa a mediados de 1998. | |
| Entered from a written copy, not recorded. (the reading page and the website) | Anotada de una copia escrita, no grabada. | The design's own Spanish. |
| Needs a date and the words (the dim Done's hint) | Necesita una fecha y las palabras | ★ |
| August 1998 / 1998 (a date known only to the month or the year) | agosto de 1998 / 1998 | Short form "ago 1998". Everywhere the date is shown: home, list, reading page, shared text, PDF and its file name, the website. |
| Six blessings since 1998 | Seis bendiciones desde 1998 | When the first is known only to the year. |

## Sharing (reading page, and the shared text and PDF)

| English | Spanish | Note |
|---|---|---|
| Share (the icon, for VoiceOver) | Compartir | |
| Share this blessing | Compartir esta bendición | |
| As text | Como texto | |
| The words, to paste or send in a message. | Las palabras, para pegar o enviar en un mensaje. | |
| As a PDF | Como PDF | |
| A page to print or keep. | Una página para imprimir o guardar. | |
| Once it leaves this phone, it is no longer private to it. | Una vez que sale de este teléfono, ya no es privada. | ★ The English "private to it" has no neat Spanish; this says "it is no longer private". |
| 2 of 3 (the PDF's footer) | 2 de 3 | |
| March 3, 2026 (in a shared file's name) | 3 de marzo de 2026 | "Comfort before surgery, 3 de marzo de 2026.pdf"; the title is never translated |

The shared text and the PDF use the reading page's own lines: the long date, "Una bendición de …"
and "Para …".

## A blessing file (sending, and the sheet when one arrives)

| English | Spanish | Note |
|---|---|---|
| As a blessing file | Como archivo de bendición | |
| Opens in Upon Thy Head on another iPhone. | Se abre en Upon Thy Head en otro iPhone. | |
| A blessing from Dad | Una bendición de Papá | the reading page's line |
| A blessing (no giver) | Una bendición | |
| Keep it with your blessings? | ¿Guardarla con tus bendiciones? | |
| Keep | Guardar | |
| Not now | Ahora no | |
| You already have this blessing. | Ya tienes esta bendición. | |
| You already have this blessing, and this copy is different. | Ya tienes esta bendición, y esta copia es diferente. | |
| Replace mine | Reemplazar la mía | |
| Keep mine | Conservar la mía | ★ "Guardar la mía" would echo Keep = Guardar, but reads as "save mine"; "Conservar" says keep it as it is. |
| This blessing was made with a newer version of Upon Thy Head. Update the app to open it. | Esta bendición se hizo con una versión más reciente de Upon Thy Head. Actualiza la app para abrirla. | |
| This file could not be read. | No se pudo leer este archivo. | |
| OK | OK | as iOS's own alerts in Latin American Spanish |
| Blessing (the file type, in Files and the share sheet) | Bendición | app/ios/Runner/es.lproj/InfoPlist.strings |

## The first run (opening, welcome, permissions, the practice)

Shown once, on a fresh install. The app's name is the same in both languages.

| English | Spanish |
|---|---|
| Record a blessing as it is given. | Graba una bendición mientras se da. |
| The words are written on this phone. Nothing leaves it unless you share it. | Las palabras se escriben en este teléfono. Nada sale de él si tú no lo compartes. |
| The words as they were spoken are always kept. | Las palabras tal como se dijeron siempre se guardan. |
| Free. No account. No ads. | Gratis. Sin cuenta. Sin anuncios. |
| Continue | Continuar |
| A few things first | Primero, unas cosas |
| Tap Allow beside each, and the phone will ask. | Toca Permitir junto a cada una y el teléfono te preguntará. |
| Microphone | Micrófono |
| To hear the blessing as it is given. | Para oír la bendición mientras se da. |
| Speech recognition | Reconocimiento de voz |
| To write the words down, on this phone. | Para escribir las palabras, en este teléfono. |
| Location | Ubicación |
| To find the sky above you, not the Salt Lake Temple's. Allow Once is enough. | Para encontrar el cielo sobre ti, no el del Templo de Salt Lake. Con «Permitir una vez» basta. |
| To keep your blessings locked. | Para mantener tus bendiciones bloqueadas. |
| Required (beside the microphone's and speech recognition's titles) | Obligatorio ★ "Necesario" is softer; both agree with micrófono and reconocimiento. |
| Optional (beside location's and Face ID's) | Opcional |
| Allow (each row's button) | Permitir |
| Allow microphone (VoiceOver, for that button; "Allow speech recognition", "Allow location", "Allow Face ID") | Permitir micrófono ("Permitir reconocimiento de voz", "Permitir ubicación", "Permitir Face ID") ★ without the article, as iOS labels its own switches. |
| Off (a refused row, beside its Settings button) | Desactivado; Desactivada for Ubicación; Desactivadas for Android's Notificaciones (agrees with the row's name, on screen and to TalkBack) |
| Settings (that button) | Configuración ★ the open question of "Ajustes" or "Configuración" applies here too. |
| Open Settings to allow microphone (VoiceOver, for that button) | Abrir Configuración para permitir micrófono |
| Not answered yet (VoiceOver, a row not yet answered) | Sin responder |
| The sky above the Salt Lake Temple will be used. (location refused) | Se usará el cielo sobre el Templo de Salt Lake. |
| Allow the microphone and speech recognition to go on. (above Continue while it is unavailable) | Permite el micrófono y el reconocimiento de voz para seguir. |
| Allow the microphone to go on. | Permite el micrófono para seguir. |
| Allow speech recognition to go on. | Permite el reconocimiento de voz para seguir. |
| Allowed (VoiceOver, a row's state: "Microphone. Required. To hear the blessing as it is given. Allowed") | Permitido ★ stays masculine for every row, agreeing with the permission, not the row's name. "Permitida" for Ubicación is the other choice. |
| The phone is asking now (VoiceOver, while a row's question is up) | El teléfono está preguntando |
| Try a few words first? | ¿Probar primero con unas palabras? |
| Say anything, then hold Amen. You will see what the phone wrote. Nothing is kept. | Di cualquier cosa y luego mantén presionado Amén. Verás lo que escribió el teléfono. No se guarda nada. |
| Try it | Probar |
| Not now | Ahora no |
| Practice (the recording screen's title) | Práctica |
| Listening, for practice | Escuchando, de práctica ★ "Escuchando (práctica)" may read more naturally. |
| This is only practice. Nothing is kept. | Es solo una práctica. No se guarda nada. |
| What the phone wrote | Lo que escribió el teléfono |
| Nothing from the practice is kept. | No se guarda nada de la práctica. |
| Writing the words… | Escribiendo las palabras… |
| This phone cannot write down words in this language yet. A real recording is still kept, and its words are written when the phone can. | Este teléfono todavía no puede escribir las palabras en este idioma. Una grabación de verdad sí se guarda, y sus palabras se escriben cuando el teléfono pueda. |
| Nothing was heard. Try again when you record a blessing. | No se oyó nada. Inténtalo de nuevo cuando grabes una bendición. |
| The words could not be written this time. | Esta vez no se pudieron escribir las palabras. |
| A blessing has been shared with you. (a first launch from a blessing file) | Alguien compartió una bendición contigo. |
| Keep your blessings locked (under iOS's Face ID question, asked on Keep) | Mantener tus bendiciones bloqueadas |

## The system's questions (app/ios/Runner/es.lproj/InfoPlist.strings)

iOS shows these under its own question. Apple writes the question's title and buttons, in the
phone's language.

| English | Spanish |
|---|---|
| Upon Thy Head listens only while you record a blessing. The audio stays on this phone. | Upon Thy Head escucha solo mientras grabas una bendición. El audio se queda en este teléfono. |
| Speech is turned into text on this phone. Nothing is sent anywhere. | La voz se convierte en texto en este teléfono. No se envía nada a ningún lado. |
| Used once to place your first blessing's light in the sky where it was given. Allow Once is enough. | Se usa una vez para poner la luz de tu primera bendición en el cielo donde se dio. Con «Permitir una vez» basta. |
| Unlocks your blessings. | Desbloquea tus bendiciones. |

«Permitir una vez» matches Apple's button: on a simulator set to Spanish (United States),
`app/tool/spanish_prompts.sh` shows all three questions in Spanish and taps that button by name
(screenshots in `design/sim/spanish/prompts/`).

## Android: writing the words on the phone

Android only (the iPhone writes the words with its own recogniser and shows none of these). The
first-run step, After Amen, the review page and Settings.

| English | Spanish | Note |
|---|---|---|
| Writing the words down | Escribir las palabras | The title of the download step |
| A one-time download of 58 MB lets this phone write your blessings in words. Your voice never leaves the phone. | Una descarga única de 58 MB permite que este teléfono escriba tus bendiciones en palabras. Tu voz nunca sale del teléfono. | |
| Download | Descargar | |
| Later | Más tarde | Beside Download |
| This will use mobile data. | Esto usará datos móviles. | Only on a metered connection |
| Downloading… 12 of 58 MB | Descargando… 12 de 58 MB | |
| Waiting for a connection. The download carries on by itself. | Esperando una conexión. La descarga sigue sola. | |
| Checking the download… | Comprobando la descarga… | |
| Ready. This phone can write your blessings in words. | Listo. Este teléfono ya puede escribir tus bendiciones en palabras. | |
| This phone needs 40 MB more free space for the download. Free some space, then try again. | Este teléfono necesita 40 MB más de espacio libre para la descarga. Libera espacio y vuelve a intentarlo. | |
| The download was not complete or not right, so it was not used. Try again. | La descarga no llegó completa o no era correcta, así que no se usó. Vuelve a intentarlo. | |
| The download could not be found. Try again later. | No se encontró la descarga. Vuelve a intentarlo más tarde. | |
| Try again | Volver a intentar | |
| The words will be written on this phone once its one-time download is done. The recording stays here until then. | Las palabras se escribirán en este teléfono cuando termine su descarga única. La grabación se queda aquí hasta entonces. | After Amen, without the download |
| The words will be written on this phone once its one-time download is done. The recording is kept until then. You can also type them here. | Las palabras se escribirán en este teléfono cuando termine su descarga única. La grabación se guarda hasta entonces. También puedes escribirlas aquí. | Review page, without the download |
| 3 of 12 parts written | 3 de 12 partes escritas | |
| 0 of 1 part written | 0 de 1 parte escrita | A blessing in one part |
| Writing goes on while the app is open. If you leave, it carries on from here next time. | Se sigue escribiendo mientras la app está abierta. Si sales, continúa desde aquí la próxima vez. | |
| Carried on from part 4, where it stopped. | Continuó desde la parte 4, donde se había quedado. | |
| Written on this phone. Listen back to check them: a word can be missed. | Escritas en este teléfono. Escucha la grabación para revisarlas: alguna palabra puede faltar. | Review page, above the words |
| Writing the words | Escribir las palabras | Settings row |
| On this phone, 58 MB | En este teléfono, 58 MB | Settings |
| Not downloaded | Sin descargar | Settings |
| Remove | Quitar | Settings |

## Sending and stopping links (added 2026-11-25)

| English | Spanish | Note |
|---|---|---|
| Its link keeps working until it stops. (after sending, a blessing passed along, with a live link) | Su enlace sigue funcionando hasta que se detenga. | |
| Deleting this copy does not remove the shared file. (the same, sent only as a file) | Eliminar esta copia no borra el archivo compartido. | |
| It will no longer open, and the locked copy is erased. Anyone who kept the blessing still has it. (stopping one blessing's link) | Ya no se abrirá y se borra la copia cerrada. Quien ya guardó la bendición la conserva. | |
| … Anyone who saved blessings from this link still has them. (stopping a whole ring's link) | … Quien ya guardó bendiciones de este enlace las conserva. | |
| Emma’s ring (a ring's link in Your links) | El anillo de Emma | Shown in the phone's language now, whichever language the link was made in. |

## Lists of names

"Kept for you by Dad and Mom" is "Guardadas para ti por Papá y Mamá". Before a name that begins with
the sound of i, "y" becomes "e": "Ana e Isabel", "Ana e Hilda", "Ana e Íñigo"; but not where the i
glides into the next vowel ("Ana y Hiedra", "Ana y Ian") or is a Y ("Ana y Yolanda"). ★ Decided by
spelling, past any opening quotation mark ("Ana e «Isabel»"), so an English name such as "Ivy",
said with "ai", still takes "e". No list in the app is joined with "o", so "u" before /o/ does not
arise.

## iOS's own text menu

Flutter's Spanish for iOS's dictionary action, "Look Up", is "Mirar hacia arriba" (a literal
mistranslation). The app overrides it with **"Consultar"**, the word iOS's own Spanish edit menu
uses (`appLocalizationsDelegates` in `app/lib/cupertino_spanish.dart`, the list `main.dart` gives
the app). Every other item in that menu is Flutter's Spanish.

## Words used throughout

bendición (blessing) · Para mí · Nueva bendición · Comenzar · Amén · Descartar · Revisar ahora ·
Guardar para después · Configuración · Bloqueo de la app · grabación (recording) · las palabras (the
words) · teléfono (phone) where English says phone, iPhone where English says iPhone · "tú"
throughout.

## Left as they are on purpose

- **Language names** in Settings and on the recording screen are each language's own name:
  "English" and "Español" in both languages, as iOS lists languages. ★ "Inglés" is the other choice.
- **Tags** suggested when tagging are the tags already used on other blessings, so on a phone
  with the sample blessings they are English ("Healing", "Family"). Tags are never translated.
