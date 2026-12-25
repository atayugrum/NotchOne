// The Changes page: each release's notes in every language, newest first. The same notes
// are in the app (WhatsNew.swift), which shows them in the notch after an update.
(() => {
  const releases = [
    {
      label: { en: "Beta 7", tr: "Beta 7", de: "Beta 7", es: "Beta 7" },
      date: "2026-12-25",
      items: {
        en: [
          "Pasha's run, a little game in his garden: press Run on his tab and jump over what's in his way, through eight levels in eight places or on and on without end.",
          "Balls and bones on the way earn him stars. All 24 of them bring him a superhero cape, to wear in the notch and out on the screen.",
          "His clothes fit him from every side: the raincoat covers his back, the scarf goes round his neck and flies behind him, and hats stay on when he tilts his head.",
        ],
        tr: [
          "Pasha'nın koşusu, bahçesinde küçük bir oyun: sekmesindeki Koş'a bas ve önüne çıkanların üstünden atla. Sekiz ayrı yerde sekiz bölüm var, bir de hiç bitmeyen koşu.",
          "Yoldaki toplar ve kemikler ona yıldız kazandırıyor. 24 yıldızın hepsi bir süper kahraman pelerini getiriyor; onu notch'ta da ekranda da giyebiliyor.",
          "Kıyafetleri artık her yandan üstüne oturuyor: yağmurluk sırtını örtüyor, atkı boynunu sarıp arkasında uçuşuyor, başını eğince şapkası yerinde kalıyor.",
        ],
        de: [
          "Pashas Lauf, ein kleines Spiel in seinem Garten: Klick in seinem Tab auf „Rennen“ und spring über alles, was im Weg ist, durch acht Level an acht Orten oder endlos weiter.",
          "Bälle und Knochen unterwegs bringen ihm Sterne. Alle 24 zusammen bringen ihm einen Superheldenumhang, für die Notch und draußen auf dem Bildschirm.",
          "Seine Kleidung sitzt jetzt von allen Seiten: Der Regenmantel bedeckt seinen Rücken, der Schal liegt um seinen Hals und flattert hinter ihm her, und Mützen bleiben sitzen, wenn er den Kopf neigt.",
        ],
        es: [
          "La carrera de Pasha, un pequeño juego en su jardín: pulsa Correr en su pestaña y salta lo que encuentre en el camino, en ocho niveles y ocho lugares o sin fin.",
          "Las pelotas y los huesos del camino le dan estrellas. Las 24 le consiguen una capa de superhéroe, para el notch y para la pantalla.",
          "Su ropa le queda bien desde todos los lados: el impermeable le cubre el lomo, la bufanda le rodea el cuello y ondea tras él, y los gorros no se mueven cuando ladea la cabeza.",
        ],
      },
    },
    {
      label: { en: "Beta 6", tr: "Beta 6", de: "Beta 6", es: "Beta 6" },
      date: "2026-12-22",
      items: {
        en: [
          "Pasha moves like a real dog: every one of his motions is redrawn, and his paws keep up with the ground when he walks and runs.",
          "Notifications show longer titles on two lines, and the notch grows to fit them. Rest the pointer on a tab's icon to see its name.",
          "Easier to read: clearer text on the glass, and a Large text size in Settings → Appearance.",
          "NotchOne follows the Mac's Reduce Motion setting, and its controls have names for VoiceOver.",
          "Fixes: NotchOne uses far less memory when left running, the Allow buttons work on macOS 27.3, the Privacy page no longer freezes the app, volume and brightness show in the notch on external displays, and Pasha no longer vanishes after you call him home.",
        ],
        tr: [
          "Pasha artık gerçek bir köpek gibi hareket ediyor: bütün hareketleri yeniden çizildi, yürürken ve koşarken patileri yere uyuyor.",
          "Bildirimlerde uzun başlıklar iki satırda görünüyor, notch da onlara göre uzuyor. Adını görmek için imleci bir sekmenin simgesinin üstüne getir.",
          "Daha kolay okunuyor: camın üstündeki yazılar daha belirgin, Ayarlar → Görünüm'de Büyük yazı boyutu var.",
          "NotchOne, Mac'in Hareketi Azalt ayarına uyuyor; düğmelerinin VoiceOver için adları var.",
          "Düzeltmeler: NotchOne uzun süre açık kalınca çok daha az bellek kullanıyor, İzin ver düğmeleri macOS 27.3'te çalışıyor, Gizlilik sayfası artık uygulamayı dondurmuyor, harici ekranlarda ses ve parlaklık notch'ta görünüyor, Pasha eve çağrıldıktan sonra artık kaybolmuyor.",
        ],
        de: [
          "Pasha bewegt sich wie ein echter Hund: Jede seiner Bewegungen ist neu gezeichnet, und beim Gehen und Laufen passen seine Pfoten zum Boden.",
          "Mitteilungen zeigen längere Titel in zwei Zeilen, und die Notch wächst mit. Halte den Zeiger auf das Symbol eines Tabs, um seinen Namen zu sehen.",
          "Besser lesbar: deutlicherer Text auf dem Glas und eine große Textgröße unter Einstellungen → Erscheinungsbild.",
          "NotchOne beachtet die Mac-Einstellung „Bewegung reduzieren“, und seine Bedienelemente haben Namen für VoiceOver.",
          "Fehlerbehebungen: NotchOne braucht im Dauerbetrieb viel weniger Speicher, die Erlauben-Tasten funktionieren unter macOS 27.3, die Seite „Datenschutz“ friert die App nicht mehr ein, Lautstärke und Helligkeit erscheinen auf externen Bildschirmen in der Notch, und Pasha verschwindet nicht mehr, nachdem du ihn nach Hause gerufen hast.",
        ],
        es: [
          "Pasha se mueve como un perro de verdad: todos sus movimientos están redibujados y, al andar y correr, sus patas siguen el suelo.",
          "Las notificaciones muestran los títulos largos en dos líneas y el notch crece para que quepan. Deja el puntero sobre el icono de una pestaña para ver su nombre.",
          "Más fácil de leer: texto más claro sobre el cristal y un tamaño de texto grande en Ajustes → Apariencia.",
          "NotchOne respeta el ajuste Reducir movimiento del Mac, y sus controles tienen nombre para VoiceOver.",
          "Correcciones: NotchOne usa mucha menos memoria cuando lleva tiempo abierto, los botones Permitir funcionan en macOS 27.3, la página Privacidad ya no congela la app, el volumen y el brillo se ven en el notch en pantallas externas, y Pasha ya no desaparece después de llamarlo a casa.",
        ],
      },
    },
    {
      label: { en: "Beta 5", tr: "Beta 5", de: "Beta 5", es: "Beta 5" },
      date: "2026-12-21",
      items: {
        en: [
          "Fixes: a monitor NotchOne took out of the display layout always comes back now, also when NotchOne quits unexpectedly.",
        ],
        tr: [
          "Düzeltme: NotchOne'ın ekran düzeninden çıkardığı bir monitör artık her zaman geri geliyor, NotchOne beklenmedik şekilde kapansa bile.",
        ],
        de: [
          "Fehlerbehebung: Ein Monitor, den NotchOne aus der Bildschirmanordnung genommen hat, kommt jetzt immer zurück, auch wenn NotchOne unerwartet beendet wird.",
        ],
        es: [
          "Corrección: un monitor que NotchOne quitó de la disposición de pantallas ahora siempre vuelve, incluso si NotchOne se cierra de forma inesperada.",
        ],
      },
    },
    {
      label: { en: "Beta 4", tr: "Beta 4", de: "Beta 4", es: "Beta 4" },
      date: "2026-12-21",
      items: {
        en: [
          "The notch moves like the iPhone's Dynamic Island: rest the pointer on it and it swells a little, then opens with a gentle bounce. In click mode it gives like a button when you press it.",
          "Nothing sits beside the notch any more: it stays out of sight until something happens, then opens downward, right under the notch.",
          "When music starts, sound bars fill the strip under the notch for a moment, in the colours of the album cover.",
          "Pasha peeks out from under the notch now and then, and finds his way to the notch on whichever display it's on.",
          "On displays without a notch, the pill now fits inside the menu bar. Fixes: Pasha no longer jumps to the main display when you drop him on another one.",
        ],
        tr: [
          "Notch artık iPhone'daki Dynamic Island gibi hareket ediyor: imleci üstünde tutunca hafifçe şişiyor, sonra yumuşak bir sekmeyle açılıyor. Tıklama modunda basınca bir düğme gibi içe çöküyor.",
          "Notch'un yanında artık hiçbir şey durmuyor: bir şey olana kadar görünmüyor, olunca hemen altına doğru açılıyor.",
          "Müzik başlayınca ses çubukları, albüm kapağının renkleriyle bir anlığına notch'un altındaki şeridi dolduruyor.",
          "Pasha arada bir notch'un altından görünüyor ve notch hangi ekrandaysa yolunu oraya buluyor.",
          "Notch'u olmayan ekranlarda hap artık menü çubuğunun içine sığıyor. Düzeltme: Pasha'yı başka bir ekrana bırakınca artık ana ekrana atlamıyor.",
        ],
        de: [
          "Die Notch bewegt sich wie die Dynamic Island des iPhone: Lass den Zeiger darauf ruhen, dann wölbt sie sich leicht und öffnet sich mit einem sanften Federn. Im Klickmodus gibt sie beim Drücken nach wie eine Taste.",
          "Neben der Notch sitzt nichts mehr: Sie bleibt unsichtbar, bis etwas passiert, und öffnet sich dann nach unten, direkt unter der Notch.",
          "Wenn Musik startet, füllen Klangbalken kurz den Streifen unter der Notch, in den Farben des Albumcovers.",
          "Pasha schaut ab und zu unter der Notch hervor und findet den Weg zur Notch, egal auf welchem Bildschirm sie ist.",
          "Auf Bildschirmen ohne Notch passt die Pille jetzt in die Menüleiste. Fehlerbehebung: Pasha springt nicht mehr auf den Hauptbildschirm, wenn du ihn auf einem anderen absetzt.",
        ],
        es: [
          "El notch se mueve como la Dynamic Island del iPhone: deja el puntero encima y se hincha un poco, luego se abre con un rebote suave. En el modo de clic, cede como un botón al pulsarlo.",
          "Ya no hay nada al lado del notch: no se ve hasta que pasa algo, y entonces se abre hacia abajo, justo debajo.",
          "Cuando empieza la música, unas barras de sonido llenan por un momento la franja bajo el notch, con los colores de la portada.",
          "Pasha se asoma de vez en cuando por debajo del notch y encuentra el camino hasta él en la pantalla donde esté.",
          "En pantallas sin notch, la píldora ahora cabe dentro de la barra de menús. Corrección: Pasha ya no salta a la pantalla principal cuando lo sueltas en otra.",
        ],
      },
    },
    {
      label: { en: "Beta 3", tr: "Beta 3", de: "Beta 3", es: "Beta 3" },
      date: "2026-12-18",
      items: {
        en: [
          "Pasha moves more smoothly, has new moments like sniffing, yawning and chasing his tail, and wears his outfit in every pose.",
          "Pasha stands on the Dock and on top of your windows, and rides along when you move one.",
          "Volume and brightness right on Home, next to new, simpler buttons.",
          "A cleaner look: the glass flows out of the notch without a frame, and Home and Now Playing use their room better.",
          "Fixes: downloads no longer land on Pasha twice, the Privacy page shows each permission as it really is and opens the right place in System Settings, and displays without a notch now get the pill shape.",
        ],
        tr: [
          "Pasha daha akıcı hareket ediyor; koklama, esneme, kuyruk kovalama gibi yeni anları var ve kıyafetini her pozda giyiyor.",
          "Pasha artık Dock'un ve pencerelerinin üstünde duruyor; bir pencereyi taşıdığında onunla birlikte gidiyor.",
          "Ses ve parlaklık artık ana sayfada, yenilenen sade düğmelerin yanında.",
          "Daha temiz bir görünüm: cam, çerçevesiz şekilde notch'tan akıyor; ana sayfa ve Şimdi Çalıyor alanı daha iyi kullanıyor.",
          "Düzeltmeler: indirilenler artık Pasha'ya iki kez düşmüyor, Gizlilik sayfası her iznin gerçek durumunu gösterip Sistem Ayarları'nda doğru yeri açıyor, notch'u olmayan ekranlar artık hap şeklini alıyor.",
        ],
        de: [
          "Pasha bewegt sich flüssiger, hat neue Momente wie Schnüffeln, Gähnen und Schwanzjagen und trägt sein Outfit in jeder Pose.",
          "Pasha steht auf dem Dock und auf deinen Fenstern und fährt mit, wenn du eins verschiebst.",
          "Lautstärke und Helligkeit direkt auf der Startseite, neben neuen, schlichteren Tasten.",
          "Ein klareres Aussehen: Das Glas fließt ohne Rahmen aus der Notch, und Startseite und Wiedergabe nutzen ihren Platz besser.",
          "Fehlerbehebungen: Downloads landen nicht mehr doppelt bei Pasha, die Datenschutzseite zeigt jede Berechtigung so, wie sie wirklich ist, und öffnet die richtige Stelle in den Systemeinstellungen, und Bildschirme ohne Notch bekommen jetzt die Pillenform.",
        ],
        es: [
          "Pasha se mueve con más fluidez, tiene nuevos momentos como olfatear, bostezar y perseguirse la cola, y lleva su atuendo en todas las poses.",
          "Pasha se sube al Dock y encima de tus ventanas, y se va con ella cuando mueves una.",
          "Volumen y brillo directamente en Inicio, junto a botones nuevos y más sencillos.",
          "Un aspecto más limpio: el cristal sale del notch sin marco, e Inicio y Reproduciendo aprovechan mejor su espacio.",
          "Correcciones: las descargas ya no caen dos veces sobre Pasha, la página de Privacidad muestra cada permiso tal como está y abre el lugar correcto en Ajustes del Sistema, y las pantallas sin notch ahora tienen la forma de píldora.",
        ],
      },
    },
    {
      label: { en: "Beta 2", tr: "Beta 2", de: "Beta 2", es: "Beta 2" },
      date: "2026-12-17",
      items: {
        en: [
          "A new setup tour: pick the look, size, screens, tabs, Pasha and your monitors right in the notch.",
          "NotchOne now speaks German and Spanish.",
          "The glass colour shows clearly; with album tint on, the album's colour takes over while music plays.",
          "Name your monitor's inputs right in the notch.",
          "In Pasha's garden you can pick a toy to play with, and he wears his outfit out on the screen too.",
          "Fixes: menus in Settings no longer close the notch, switching the language and opening at login work again, and Settings tells you when a permission is missing.",
        ],
        tr: [
          "Yeni kurulum turu: görünümü, boyutu, ekranları, sekmeleri, Pasha'yı ve monitörlerini doğrudan notch'ta seç.",
          "NotchOne artık Almanca ve İspanyolca da konuşuyor.",
          "Cam rengi artık belirgin; albüm rengi açıksa müzik çalarken albümün rengi geçerli olur.",
          "Monitör girişlerine doğrudan notch'ta ad ver.",
          "Pasha'nın bahçesinde oynamak için oyuncak seçebilirsin; ekranda gezerken de kıyafetini giyer.",
          "Düzeltmeler: Ayarlar'daki menüler artık notch'u kapatmıyor, dil değiştirme ve oturum açılışında başlatma yeniden çalışıyor, eksik bir izin olduğunda Ayarlar bunu söylüyor.",
        ],
        de: [
          "Eine neue Einrichtungstour: Wähle Aussehen, Größe, Bildschirme, Tabs, Pasha und deine Monitore direkt in der Notch.",
          "NotchOne spricht jetzt auch Deutsch und Spanisch.",
          "Die Glasfarbe ist jetzt deutlich zu sehen; mit Albumfarbe übernimmt die Farbe des Albums, solange Musik läuft.",
          "Benenne die Eingänge deiner Monitore direkt in der Notch.",
          "In Pashas Garten kannst du ein Spielzeug zum Spielen wählen, und auch auf dem Bildschirm trägt er sein Outfit.",
          "Fehlerbehebungen: Menüs in den Einstellungen schließen die Notch nicht mehr, Sprachwechsel und das Öffnen beim Anmelden funktionieren wieder, und die Einstellungen sagen dir, wenn eine Berechtigung fehlt.",
        ],
        es: [
          "Un nuevo recorrido de configuración: elige el aspecto, el tamaño, las pantallas, las pestañas, a Pasha y tus monitores directamente en el notch.",
          "NotchOne ahora también habla alemán y español.",
          "El color del cristal ahora se ve con claridad; con el color del álbum activado, manda el color del álbum mientras suena música.",
          "Pon nombre a las entradas de tus monitores directamente en el notch.",
          "En el jardín de Pasha puedes elegir un juguete para jugar, y también lleva su atuendo cuando pasea por la pantalla.",
          "Correcciones: los menús de Ajustes ya no cierran el notch, el cambio de idioma y la apertura al iniciar sesión vuelven a funcionar, y Ajustes te avisa cuando falta un permiso.",
        ],
      },
    },
    {
      label: { en: "Beta 1", tr: "Beta 1", de: "Beta 1", es: "Beta 1" },
      date: "2026-12-17",
      items: {
        en: [
          "The first beta: NotchOne carries beta numbers until the 1.0 launch.",
          "A longer tour that sets things up as you go.",
          "Many fixes in Settings.",
        ],
        tr: [
          "İlk beta: NotchOne 1.0 tanıtımına kadar beta numaralarıyla ilerliyor.",
          "Kurulumu adım adım yaptıran daha kapsamlı bir tur.",
          "Ayarlar'da birçok düzeltme.",
        ],
        de: [
          "Die erste Beta: Bis zum Start von 1.0 trägt NotchOne Beta-Nummern.",
          "Eine ausführlichere Tour, die alles unterwegs einrichtet.",
          "Viele Korrekturen in den Einstellungen.",
        ],
        es: [
          "La primera beta: NotchOne usa números de beta hasta el lanzamiento de la 1.0.",
          "Un recorrido más completo que lo configura todo sobre la marcha.",
          "Muchas correcciones en Ajustes.",
        ],
      },
    },
  ];

  const list = document.getElementById("releases");
  if (!list) return;

  function render() {
    const lang = document.documentElement.lang in releases[0].items ? document.documentElement.lang : "en";
    const format = new Intl.DateTimeFormat(lang, { day: "numeric", month: "long", year: "numeric" });
    list.replaceChildren(...releases.map((release) => {
      const tile = document.createElement("section");
      tile.className = "tile release";
      const title = document.createElement("h2");
      title.textContent = release.label[lang];
      const date = document.createElement("time");
      date.dateTime = release.date;
      date.textContent = format.format(new Date(`${release.date}T12:00:00`));
      const items = document.createElement("ul");
      items.append(...release.items[lang].map((text) => {
        const item = document.createElement("li");
        item.textContent = text;
        return item;
      }));
      tile.append(title, date, items);
      return tile;
    }));
  }

  render();
  addEventListener("langchange", render);
})();
