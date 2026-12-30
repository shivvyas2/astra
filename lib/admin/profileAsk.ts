import type { ProfilePart } from "./completeness";
import type { ReviewLanguage } from "./reviewAsk";

/** A ready-made note asking one person to fill in the profile parts they are missing. Client-safe. */

const PART: Record<ReviewLanguage, Record<ProfilePart, string>> = {
  en: { picture: "a profile picture", "first name": "your first name", "last name": "your last name", "birth place": "your birth place", "birth time": "your birth time" },
  hi: { picture: "प्रोफ़ाइल फ़ोटो", "first name": "आपका नाम", "last name": "आपका उपनाम", "birth place": "जन्म स्थान", "birth time": "जन्म का समय" },
  gu: { picture: "પ્રોફાઇલ ફોટો", "first name": "તમારું નામ", "last name": "તમારી અટક", "birth place": "જન્મ સ્થળ", "birth time": "જન્મનો સમય" },
};

const COPY: Record<ReviewLanguage, { hi: string; list: string; time: string; where: string }> = {
  en: {
    hi: "Hi",
    list: "Your Astrya profile is almost complete. Still to add:",
    time: "Your birth time sets your rising sign and houses, so readings get more exact with it. If you don't know it, you can leave it as it is.",
    where: "Open your profile in Astrya to add it.",
  },
  hi: {
    hi: "नमस्ते",
    list: "आपकी Astrya प्रोफ़ाइल लगभग पूरी है। बस यह जोड़ना बाकी है:",
    time: "जन्म के समय से आपका लग्न और भाव तय होते हैं, इसलिए उससे रीडिंग ज़्यादा सटीक होती है। अगर समय पता न हो, तो इसे ऐसे ही रहने दें।",
    where: "इसे जोड़ने के लिए Astrya में अपनी प्रोफ़ाइल खोलें।",
  },
  gu: {
    hi: "નમસ્તે",
    list: "તમારી Astrya પ્રોફાઇલ લગભગ પૂરી છે. બસ આટલું ઉમેરવાનું બાકી છે:",
    time: "જન્મના સમયથી તમારું લગ્ન અને ભાવ નક્કી થાય છે, તેથી તેનાથી રીડિંગ વધુ સચોટ બને છે. જો સમય ખબર ન હોય, તો તેને એમ જ રહેવા દો.",
    where: "તે ઉમેરવા માટે Astrya માં તમારી પ્રોફાઇલ ખોલો.",
  },
};

export function profileDraft(language: ReviewLanguage, firstName: string, missing: ProfilePart[]): string {
  const c = COPY[language];
  return [
    firstName ? `${c.hi} ${firstName},` : `${c.hi},`,
    `${c.list} ${missing.map((p) => PART[language][p]).join(", ")}.`,
    ...(missing.includes("birth time") ? [c.time] : []),
    c.where,
  ].join("\n\n");
}
