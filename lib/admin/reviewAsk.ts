/** A ready-made note asking one person for an App Store rating and for feedback. Client-safe. */

/** The listing's "Write a Review" page, the same one the iPhone app's Profile opens. */
export const REVIEW_URL = "https://apps.apple.com/app/id6805243295?action=write-review";

export const REVIEW_LANGUAGES = [
  { key: "en", label: "English" },
  { key: "hi", label: "Hindi" },
  { key: "gu", label: "Gujarati" },
] as const;
export type ReviewLanguage = (typeof REVIEW_LANGUAGES)[number]["key"];

/**
 * Whether a note asks for a review. Such a note is never sent as a
 * notification: Apple does not allow push for promotion (4.5.4), and its own
 * rating sheet is the only prompt that may interrupt someone (5.6.1).
 */
export const asksForReview = (text: string) => /apps\.apple\.com\/\S*id6805243295/i.test(text);

/**
 * Asks everyone the same way: for an honest rating, with nothing offered for
 * it, and the feedback address beside it whether they are happy or not.
 */
export function reviewDraft(language: ReviewLanguage, firstName: string, email: string): string {
  const mail = `[${email}](mailto:${email})`;
  const hello = (word: string) => (firstName ? `${word} ${firstName},` : `${word},`);
  const draft: Record<ReviewLanguage, string[]> = {
    en: [
      hello("Hi"),
      "Thank you for using Astrya. If you have a minute, an honest rating or a short review helps other people decide whether to try it.",
      `[Rate Astrya on the App Store](${REVIEW_URL})`,
      `If something is wrong or missing, please tell us at ${mail}.`,
    ],
    hi: [
      hello("नमस्ते"),
      "Astrya इस्तेमाल करने के लिए धन्यवाद। अगर आपके पास एक मिनट हो, तो आपकी सच्ची रेटिंग या छोटी-सी समीक्षा से दूसरों को इसे आज़माने का फ़ैसला करने में मदद मिलेगी।",
      `[App Store पर Astrya को रेट करें](${REVIEW_URL})`,
      `अगर कुछ ग़लत लगे या कोई कमी हो, तो हमें ${mail} पर बताएं।`,
    ],
    gu: [
      hello("નમસ્તે"),
      "Astrya વાપરવા બદલ આભાર. જો તમારી પાસે એક મિનિટ હોય, તો તમારું સાચું રેટિંગ અથવા ટૂંકો રિવ્યૂ બીજા લોકોને તેને અજમાવવાનો નિર્ણય લેવામાં મદદ કરશે.",
      `[App Store પર Astrya ને રેટ કરો](${REVIEW_URL})`,
      `જો કંઈ ખોટું લાગે કે કંઈ ખૂટતું હોય, તો અમને ${mail} પર જણાવો.`,
    ],
  };
  return draft[language].join("\n\n");
}
