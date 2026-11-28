/**
 * Cities with a panchang page of their own: where people who search for one
 * live. Coordinates of the city centre; the zone is the one the city keeps.
 */
export type City = { slug: string; name: string; hi: string; gu: string; lat: number; lng: number; timezone: string };

const IST = "Asia/Kolkata";
export const CITIES: City[] = [
  { slug: "ahmedabad", name: "Ahmedabad", hi: "अहमदाबाद", gu: "અમદાવાદ", lat: 23.0225, lng: 72.5714, timezone: IST },
  { slug: "surat", name: "Surat", hi: "सूरत", gu: "સુરત", lat: 21.1702, lng: 72.8311, timezone: IST },
  { slug: "vadodara", name: "Vadodara", hi: "वडोदरा", gu: "વડોદરા", lat: 22.3072, lng: 73.1812, timezone: IST },
  { slug: "rajkot", name: "Rajkot", hi: "राजकोट", gu: "રાજકોટ", lat: 22.3039, lng: 70.8022, timezone: IST },
  { slug: "mumbai", name: "Mumbai", hi: "मुंबई", gu: "મુંબઈ", lat: 19.076, lng: 72.8777, timezone: IST },
  { slug: "pune", name: "Pune", hi: "पुणे", gu: "પુણે", lat: 18.5204, lng: 73.8567, timezone: IST },
  { slug: "delhi", name: "New Delhi", hi: "नई दिल्ली", gu: "નવી દિલ્હી", lat: 28.6139, lng: 77.209, timezone: IST },
  { slug: "jaipur", name: "Jaipur", hi: "जयपुर", gu: "જયપુર", lat: 26.9124, lng: 75.7873, timezone: IST },
  { slug: "lucknow", name: "Lucknow", hi: "लखनऊ", gu: "લખનઉ", lat: 26.8467, lng: 80.9462, timezone: IST },
  { slug: "varanasi", name: "Varanasi", hi: "वाराणसी", gu: "વારાણસી", lat: 25.3176, lng: 82.9739, timezone: IST },
  { slug: "indore", name: "Indore", hi: "इंदौर", gu: "ઇન્દોર", lat: 22.7196, lng: 75.8577, timezone: IST },
  { slug: "kolkata", name: "Kolkata", hi: "कोलकाता", gu: "કોલકાતા", lat: 22.5726, lng: 88.3639, timezone: IST },
  { slug: "bengaluru", name: "Bengaluru", hi: "बेंगलुरु", gu: "બેંગલુરુ", lat: 12.9716, lng: 77.5946, timezone: IST },
  { slug: "hyderabad", name: "Hyderabad", hi: "हैदराबाद", gu: "હૈદરાબાદ", lat: 17.385, lng: 78.4867, timezone: IST },
  { slug: "chennai", name: "Chennai", hi: "चेन्नई", gu: "ચેન્નઈ", lat: 13.0827, lng: 80.2707, timezone: IST },
  { slug: "new-york", name: "New York", hi: "न्यूयॉर्क", gu: "ન્યૂયોર્ક", lat: 40.7128, lng: -74.006, timezone: "America/New_York" },
  { slug: "new-jersey", name: "Edison, New Jersey", hi: "एडिसन, न्यू जर्सी", gu: "એડિસન, ન્યૂ જર્સી", lat: 40.5187, lng: -74.4121, timezone: "America/New_York" },
  { slug: "london", name: "London", hi: "लंदन", gu: "લંડન", lat: 51.5074, lng: -0.1278, timezone: "Europe/London" },
  { slug: "toronto", name: "Toronto", hi: "टोरंटो", gu: "ટોરોન્ટો", lat: 43.6532, lng: -79.3832, timezone: "America/Toronto" },
  { slug: "dubai", name: "Dubai", hi: "दुबई", gu: "દુબઈ", lat: 25.2048, lng: 55.2708, timezone: "Asia/Dubai" },
];
export const DEFAULT_CITY = CITIES.find((c) => c.slug === "delhi")!;
export const cityBySlug = (slug: unknown) => CITIES.find((c) => c.slug === slug) ?? null;
