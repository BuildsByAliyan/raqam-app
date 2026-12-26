// Poori website ki links aur text yahan se badlein.
export const site = {
  name: "RAQAM",
  tagline: "Har hisaab, ek hi jagah",
  description:
    "RAQAM dukaandaar ke liye hisaab-kitab app ka demo: bill, udhaar aur stock ek jagah.",
  repoUrl: "https://github.com/BuildsByAliyan/raqam-app",
  // GitHub Actions har build ko Releases mein isi naam se daalta hai.
  apkUrl: "https://github.com/BuildsByAliyan/raqam-app/releases/latest/download/raqam-demo.apk",
  whatsapp: "923700256087", // khaali ho to GitHub par message wala button // format: 923001234567
};

export const whatsappUrl = site.whatsapp
  ? `https://wa.me/${site.whatsapp}?text=${encodeURIComponent("RAQAM demo dekha. Apni dukaan ke liye app banwani hai.")}`
  : "";

// WhatsApp number na ho to GitHub issue par le jata hai.
export const contact = whatsappUrl
  ? { href: whatsappUrl, label: "WhatsApp par message karein" }
  : { href: `${site.repoUrl}/issues/new`, label: "GitHub par message likhein" };

// App ke demo.dart wale login se milna chahiye.
export const demoLogin = { email: "demo@raqam.test", password: "raqam123" };
