import type { Metadata } from "next";
import TextPage from "@/components/ui/TextPage";

export const metadata: Metadata = { title: "Privacy policy" };

export default function Privacy() {
  return (
    <TextPage title="Privacy policy">
      <p>Aakhri tabdeeli: 23 December 2026</p>
      <h2>Yeh website</h2>
      <p>RAQAM ek showcase demo hai. Is website par account, form, analytics ya tracking cookies nahi hain.</p>
      <h2>Phone demo</h2>
      <p>Demo ka data farzi hai. Aapke clicks kahin bheje ya mehfooz nahi kiye jate. Page dobara kholne par demo shuru se chalta hai.</p>
      <h2>Android demo app</h2>
      <p>App mein likha naam sirf aapke phone mein rehta hai. Demo email aur password app ke andar hi check hote hain. App aapka data kisi server par nahi bhejti. APK GitHub se download hoti hai.</p>
      <h2>Hosting aur bahar ke links</h2>
      <p>Hosting company server chalane ke liye IP address jaisi takneeki maloomat record kar sakti hai. GitHub ya WhatsApp ke link par un ki apni privacy policy lagu hoti hai.</p>
      <h2>Aapke message</h2>
      <p>Aap khud message bhejein to us mein likhi maloomat sirf jawab dene ke liye istemal hogi. GitHub issues sab ko nazar aate hain.</p>
    </TextPage>
  );
}
