import type { Locale } from "@/lib/i18n/config";

/**
 * What changed in each App Store version of the iPhone and iPad app, in the
 * words of its App Store "What's New", for /changelog. Versions that changed
 * nothing in the app itself (1.1.1 had only new store pictures) are left out.
 *
 * Write a version here when it is submitted, without `released`; it stays off
 * the page until it is on the App Store. Then set `released` to the month it
 * went live (YYYY-MM). Newest first. Every version needs all three languages
 * (lib/releases.test.ts checks), and no em dashes, as in lib/i18n.
 */
export type ReleaseNote = { title: string; body: string };

export type Release = {
  version: string;
  /** The month it went live on the App Store, YYYY-MM. Unset: not live yet. */
  released?: string;
  /** The version in one line: what it meant for the app. */
  headline: Record<Locale, string>;
  notes: Record<Locale, ReleaseNote[]>;
};

export const RELEASES: Release[] = [
  {
    version: "1.3.1",
    headline: { en: "A new look, drawn by hand", hi: "नया, हाथ से बना रूप", gu: "નવો, હાથે દોરેલો દેખાવ" },
    notes: {
      en: [
        { title: "A fresh look", body: "Today, Ask, Charts and Life each open on one bold title beside a hand-drawn sun, moon or planet, in a seventies-poster style. The tab bar uses the same marks, and the tab you are on glows like a neon sign." },
        { title: "Planets you can spot", body: "Every planet in the table under your chart has its own drawn mark, and Today's readings and alerts carry the mark of the planet they are about." },
        { title: "Change your picture from You", body: "Tap your picture on You to pick a new avatar or photo." },
      ],
      hi: [
        { title: "नया रूप", body: "Today, Ask, Charts और Life अब एक बड़े शीर्षक के साथ खुलते हैं, बगल में हाथ से बना सूरज, चांद या ग्रह, सत्तर के दशक के पोस्टर जैसा। नीचे की टैब पट्टी में भी यही निशान हैं, और जिस टैब पर आप हैं वह नियॉन की तरह चमकता है।" },
        { title: "हर ग्रह का अपना निशान", body: "कुंडली के नीचे की तालिका में हर ग्रह का अपना बना हुआ निशान है, और Today की रीडिंग और अलर्ट पर उस ग्रह का निशान दिखता है जिसके बारे में वे हैं।" },
        { title: "You से तस्वीर बदलें", body: "You पर अपनी तस्वीर छुएं और नया अवतार या फ़ोटो चुनें।" },
      ],
      gu: [
        { title: "નવો દેખાવ", body: "Today, Ask, Charts અને Life હવે એક મોટા શીર્ષક સાથે ખૂલે છે, બાજુમાં હાથે દોરેલો સૂર્ય, ચંદ્ર કે ગ્રહ, સિત્તેરના દાયકાના પોસ્ટર જેવો. નીચેની ટૅબ પટ્ટીમાં પણ આ જ નિશાન છે, અને જે ટૅબ પર તમે છો તે નિયૉનની જેમ ચમકે છે." },
        { title: "દરેક ગ્રહનું પોતાનું નિશાન", body: "કુંડળી નીચેના કોષ્ટકમાં દરેક ગ્રહનું પોતાનું દોરેલું નિશાન છે, અને Today નાં રીડિંગ અને અલર્ટ પર તે ગ્રહનું નિશાન દેખાય છે જેના વિશે તે છે." },
        { title: "You માંથી ચિત્ર બદલો", body: "You પર તમારા ચિત્રને સ્પર્શ કરો અને નવો અવતાર કે ફોટો પસંદ કરો." },
      ],
    },
  },
  {
    version: "1.3.0",
    released: "2026-12",
    headline: { en: "Every chart in one place", hi: "हर कुंडली एक जगह", gu: "દરેક કુંડળી એક જ જગ્યાએ" },
    notes: {
      en: [
        { title: "A Charts tab", body: "Your birth chart, Moon chart and Navamsa up front, and under Explore more: every divisional chart, Ashtakavarga, Sudarshan Chakra, Bhava Chalit, the Sun chart, the sky on any date, and a third level of dasha in Life. Each one says what it is for." },
        { title: "Where you live now", body: "Add the city you live in, in Profile. Your chart stays where you were born; today's sky, muhurat and the time of your daily readings follow where you live." },
        { title: "A picture for your profile", body: "Twelve new portrait avatars, or your own photo." },
        { title: "Also", body: "A new introduction, a simpler sign-in, and a smoother chat that stays where you are while an answer arrives." },
      ],
      hi: [
        { title: "चार्ट टैब", body: "जन्म कुंडली, चंद्र कुंडली और नवांश सबसे आगे, और Explore more में हर वर्ग कुंडली, अष्टकवर्ग, सुदर्शन चक्र, भाव चलित, सूर्य कुंडली, किसी भी तारीख का आकाश, और Life में दशा का तीसरा स्तर। हर कुंडली बताती है कि वह किस काम की है।" },
        { title: "अभी आप कहाँ रहते हैं", body: "प्रोफ़ाइल में अपना शहर जोड़ें। कुंडली जन्मस्थान की ही रहती है; आज का आकाश, मुहूर्त और रोज़ की रीडिंग का समय आपके शहर से चलता है।" },
        { title: "प्रोफ़ाइल की तस्वीर", body: "बारह नए अवतार, या अपनी फ़ोटो।" },
        { title: "और भी", body: "नई शुरुआत, आसान साइन-इन, और ऐसी चैट जो जवाब आते समय अपनी जगह पर टिकी रहती है।" },
      ],
      gu: [
        { title: "ચાર્ટ ટૅબ", body: "જન્મ કુંડળી, ચંદ્ર કુંડળી અને નવાંશ સૌથી આગળ, અને Explore more માં દરેક વર્ગ કુંડળી, અષ્ટકવર્ગ, સુદર્શન ચક્ર, ભાવ ચલિત, સૂર્ય કુંડળી, કોઈ પણ તારીખનું આકાશ, અને Life માં દશાનું ત્રીજું સ્તર. દરેક કુંડળી કહે છે કે તે શેના માટે છે." },
        { title: "તમે હાલ ક્યાં રહો છો", body: "પ્રોફાઇલમાં તમારું શહેર ઉમેરો. કુંડળી જન્મસ્થળની જ રહે છે; આજનું આકાશ, મુહૂર્ત અને રોજના રીડિંગનો સમય તમારા શહેર પ્રમાણે ચાલે છે." },
        { title: "પ્રોફાઇલનું ચિત્ર", body: "બાર નવા અવતાર, અથવા તમારો ફોટો." },
        { title: "અને વધુ", body: "નવી શરૂઆત, સરળ સાઇન-ઇન, અને એવી ચેટ જે જવાબ આવતો હોય ત્યારે પોતાની જગ્યાએ રહે છે." },
      ],
    },
  },
  {
    version: "1.2.1",
    released: "2026-11",
    headline: { en: "Charts in words you know", hi: "कुंडली आपके अपने शब्दों में", gu: "કુંડળી તમારા પોતાના શબ્દોમાં" },
    notes: {
      en: [
        { title: "Chart names your way", body: "Charts in English, Sanskrit, Hindi or Gujarati names: choose in Profile or right on the chart. Full planet names wherever they fit, and \"How to read this chart\" under every one." },
        { title: "Ask for more of your chart", body: "D9, D7 and every divisional chart, all your dasha dates, Sade Sati, ashtakavarga and good days for what you're planning, drawn right in the conversation." },
      ],
      hi: [
        { title: "कुंडली आपकी भाषा में", body: "कुंडली अब हिंदी, गुजराती, संस्कृत या अंग्रेज़ी नामों में, जो चाहें प्रोफ़ाइल में या कुंडली पर ही चुनें। जहाँ जगह हो वहाँ ग्रहों के पूरे नाम, और हर कुंडली के नीचे \"यह कुंडली कैसे पढ़ें\"।" },
        { title: "अपनी कुंडली के बारे में और पूछें", body: "D9, D7 और हर वर्ग कुंडली, दशा की सारी तारीखें, साढ़े साती, अष्टकवर्ग और आपके काम के लिए शुभ दिन, सीधे बातचीत में बने हुए।" },
      ],
      gu: [
        { title: "કુંડળી તમારી ભાષામાં", body: "કુંડળી હવે ગુજરાતી, હિંદી, સંસ્કૃત કે અંગ્રેજી નામોમાં, પ્રોફાઇલમાં કે કુંડળી પર જ જે ગમે તે પસંદ કરો. જગ્યા હોય ત્યાં ગ્રહોનાં પૂરાં નામ, અને દરેક કુંડળી નીચે \"આ કુંડળી કેવી રીતે વાંચવી\"." },
        { title: "તમારી કુંડળી વિશે વધુ પૂછો", body: "D9, D7 અને દરેક વર્ગ કુંડળી, દશાની બધી તારીખો, સાડા સાતી, અષ્ટકવર્ગ અને તમારા કામ માટે સારા દિવસો, સીધા વાતચીતમાં દોરેલા." },
      ],
    },
  },
  {
    version: "1.2",
    released: "2026-11",
    headline: { en: "Ask learns to read two charts", hi: "Ask अब दो कुंडलियां साथ पढ़ता है", gu: "Ask હવે બે કુંડળી સાથે વાંચે છે" },
    notes: {
      en: [
        { title: "Ask for more of your chart", body: "Ask for your D9, D7 or any divisional chart, every dasha date, Sade Sati, ashtakavarga, or a good day for something. Ask to see a chart and it's drawn right in the conversation. In Vedic readings." },
        { title: "Match in chat", body: "Ask about someone and Astrya can read both charts together. It shows the birth details it understood, and you check or correct them before anything is saved. Works in Vedic and Western readings." },
        { title: "Drawn by hand", body: "Your kundli and your life timeline now draw themselves like ink on paper, then settle into the clean chart you know." },
        { title: "Easier sign-in", body: "Sign in or confirm your email with a 6-digit code, on a new screen with a timer and resend. If you already have an account, Astrya now tells you." },
        { title: "Smoother start", body: "Add your birth details and see your chart first. You're asked about AI only when you open Ask." },
        { title: "Try again", body: "If a reading doesn't arrive, you can retry it with one tap." },
      ],
      hi: [
        { title: "अपनी कुंडली के बारे में और पूछें", body: "अपनी D9, D7 या कोई भी वर्ग कुंडली, दशा की हर तारीख, साढ़े साती, अष्टकवर्ग, या किसी काम के लिए शुभ दिन पूछें। कुंडली देखनी हो तो वह सीधे बातचीत में बन जाती है। वैदिक रीडिंग में।" },
        { title: "चैट में मिलान", body: "किसी के बारे में पूछें और Astrya दोनों कुंडलियां साथ पढ़ सकता है। वह जन्म की जो जानकारी समझा, वह दिखाता है, और कुछ भी सेव होने से पहले आप उसे जांच या सुधार सकते हैं। वैदिक और पश्चिमी दोनों रीडिंग में।" },
        { title: "हाथ से बनी हुई", body: "आपकी कुंडली और जीवन की समयरेखा अब कागज़ पर स्याही की तरह खुद बनती है, फिर उसी साफ़ कुंडली में बदल जाती है जिसे आप जानते हैं।" },
        { title: "आसान साइन-इन", body: "6 अंकों के कोड से साइन इन करें या ईमेल पक्का करें, नई स्क्रीन पर टाइमर और दोबारा भेजने के साथ। अगर आपका खाता पहले से है, तो Astrya अब बता देता है।" },
        { title: "आसान शुरुआत", body: "जन्म की जानकारी डालें और पहले अपनी कुंडली देखें। AI के बारे में तभी पूछा जाता है जब आप Ask खोलते हैं।" },
        { title: "फिर से कोशिश", body: "अगर कोई रीडिंग न आए, तो एक बार छूकर फिर से मंगा सकते हैं।" },
      ],
      gu: [
        { title: "તમારી કુંડળી વિશે વધુ પૂછો", body: "તમારી D9, D7 કે કોઈ પણ વર્ગ કુંડળી, દશાની દરેક તારીખ, સાડા સાતી, અષ્ટકવર્ગ, કે કોઈ કામ માટે સારો દિવસ પૂછો. કુંડળી જોવી હોય તો તે સીધી વાતચીતમાં દોરાઈ જાય છે. વૈદિક રીડિંગમાં." },
        { title: "ચેટમાં મેળાપ", body: "કોઈના વિશે પૂછો અને Astrya બંને કુંડળી સાથે વાંચી શકે છે. તે જન્મની જે માહિતી સમજ્યું તે બતાવે છે, અને કંઈ પણ સેવ થાય તે પહેલાં તમે તેને તપાસી કે સુધારી શકો છો. વૈદિક અને પશ્ચિમી બંને રીડિંગમાં." },
        { title: "હાથે દોરેલી", body: "તમારી કુંડળી અને જીવનની સમયરેખા હવે કાગળ પર શાહીની જેમ જાતે દોરાય છે, પછી એ જ સ્વચ્છ કુંડળીમાં ગોઠવાઈ જાય છે જે તમે જાણો છો." },
        { title: "સરળ સાઇન-ઇન", body: "6 આંકડાના કોડથી સાઇન ઇન કરો કે ઇમેઇલ પાક્કો કરો, નવી સ્ક્રીન પર ટાઇમર અને ફરી મોકલવાની સાથે. જો તમારું ખાતું પહેલેથી હોય, તો Astrya હવે કહી દે છે." },
        { title: "સરળ શરૂઆત", body: "જન્મની માહિતી ઉમેરો અને પહેલાં તમારી કુંડળી જુઓ. AI વિશે ત્યારે જ પૂછાય છે જ્યારે તમે Ask ખોલો." },
        { title: "ફરી પ્રયાસ", body: "જો કોઈ રીડિંગ ન આવે, તો એક સ્પર્શથી ફરી મંગાવી શકો છો." },
      ],
    },
  },
  {
    version: "1.1",
    released: "2026-11",
    headline: { en: "A bigger screen, an easier way in", hi: "बड़ी स्क्रीन, आसान साइन-इन", gu: "મોટી સ્ક્રીન, સરળ સાઇન-ઇન" },
    notes: {
      en: [
        { title: "Astrya on iPad", body: "A sidebar keeps Today, Ask, Kundli and Life in view, your kundli opens with the chart and its details side by side, and the app turns with your iPad in any orientation." },
        { title: "Sign in with your phone number", body: "Sign in or sign up with your phone number, in India and the US." },
      ],
      hi: [
        { title: "iPad पर Astrya", body: "साइडबार में Today, Ask, Kundli और Life हमेशा सामने रहते हैं, कुंडली और उसकी जानकारी साथ-साथ खुलती है, और ऐप iPad के साथ किसी भी दिशा में घूम जाता है।" },
        { title: "फ़ोन नंबर से साइन इन", body: "अपने फ़ोन नंबर से साइन इन या साइन अप करें, भारत और अमेरिका में।" },
      ],
      gu: [
        { title: "iPad પર Astrya", body: "સાઇડબારમાં Today, Ask, Kundli અને Life હંમેશાં સામે રહે છે, કુંડળી અને તેની માહિતી બાજુ-બાજુમાં ખૂલે છે, અને ઍપ iPad સાથે કોઈ પણ દિશામાં ફરે છે." },
        { title: "ફોન નંબરથી સાઇન ઇન", body: "તમારા ફોન નંબરથી સાઇન ઇન કે સાઇન અપ કરો, ભારત અને અમેરિકામાં." },
      ],
    },
  },
  {
    version: "1.0",
    released: "2026-11",
    headline: { en: "On the App Store for the first time", hi: "App Store पर पहली बार", gu: "App Store પર પહેલી વાર" },
    notes: {
      en: [{ title: "The first Astrya", body: "Your kundli, worked out from your birth details. A reading for each day on Today, Ask to talk through your chart, and Life, the timeline of your dashas." }],
      hi: [{ title: "पहला Astrya", body: "आपकी जन्म की जानकारी से बनी कुंडली। Today पर हर दिन की रीडिंग, अपनी कुंडली पर बात करने के लिए Ask, और Life, आपकी दशाओं की समयरेखा।" }],
      gu: [{ title: "પહેલું Astrya", body: "તમારી જન્મની માહિતીથી બનેલી કુંડળી. Today પર દરેક દિવસનું રીડિંગ, તમારી કુંડળી વિશે વાત કરવા Ask, અને Life, તમારી દશાઓની સમયરેખા." }],
    },
  },
];

/** Where the timeline begins: the website, before there was an app to download. */
export const WEB_START: Omit<Release, "version"> & { released: string } = {
  released: "2026-09",
  headline: { en: "It starts on the web", hi: "शुरुआत वेब से", gu: "શરૂઆત વેબથી" },
  notes: {
    en: [{ title: "The first version", body: "A website that works out your birth chart, Vedic or Western, and lets you talk it through, with your dasha periods drawn as a life timeline." }],
    hi: [{ title: "पहला वर्शन", body: "एक वेबसाइट जो आपकी वैदिक या पश्चिमी जन्म कुंडली बनाती है और उस पर बात करने देती है, आपकी दशाओं की जीवन समयरेखा के साथ।" }],
    gu: [{ title: "પહેલું વર્ઝન", body: "એક વેબસાઇટ જે તમારી વૈદિક કે પશ્ચિમી જન્મ કુંડળી બનાવે છે અને તેના વિશે વાત કરવા દે છે, તમારી દશાઓની જીવન સમયરેખા સાથે." }],
  },
};

/** The versions on the App Store, newest first: what /changelog shows. */
export function releasedVersions(releases: readonly Release[] = RELEASES): Release[] {
  return releases.filter((r) => r.released !== undefined);
}
