import { LogoMark } from "@/components/brand/Logo";
import { contact } from "@/config/site";

export default function ContactCTA() {
  return (
    <section className="px-3 pb-3 sm:px-5">
      <div className="relative overflow-hidden rounded-[3rem] bg-accent px-6 py-28 text-center text-night">
        <LogoMark className="absolute -left-20 -top-16 size-48 sm:size-80 text-night/25" />
        <LogoMark className="absolute -bottom-24 -right-16 size-56 sm:size-96 rotate-180 text-night/25" />
        <div data-reveal className="relative mx-auto max-w-3xl">
          <h2>Aap ke karobar ke liye, aap ki apni app</h2>
          <p className="mx-auto mt-6 max-w-xl text-lg text-night/75">Dukaan ho, store ho ya wholesale: aap ke kaam ka tareeqa samajh kar hum aap ke naam, rang aur zaroorat ke mutabiq app tayyar karte hain. Aaj hi apna khayal hamare sath share kijiye.</p>
          <a href={contact.href} className="mt-10 inline-block rounded-full bg-night px-10 py-5 text-lg font-semibold text-white transition hover:-translate-y-1 hover:bg-white hover:text-night">{contact.label}</a>
        </div>
      </div>
    </section>
  );
}
