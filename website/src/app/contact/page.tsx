import type { Metadata } from "next";
import TextPage from "@/components/ui/TextPage";
import { contact } from "@/config/site";

export const metadata: Metadata = { title: "Rabta" };

export default function Contact() {
  return (
    <TextPage title="Rabta karein">
      <p>Apni dukaan ke liye app banwani ho, ya demo mein koi masla ho, to message karein.</p>
      <h2>Message mein yeh likhein</h2>
      <p>Dukaan kis cheez ki hai, aur app se kaun sa kaam sab se pehle aasan karna hai.</p>
      <a href={contact.href} className="mt-8 inline-block rounded-full bg-accent px-7 py-3.5 font-semibold text-night">{contact.label}</a>
      {contact.href.includes("github.com") && (
        <p className="mt-4 text-sm">GitHub par likha gaya message sab ko nazar aata hai. Phone number ya niji maloomat na likhein.</p>
      )}
    </TextPage>
  );
}
