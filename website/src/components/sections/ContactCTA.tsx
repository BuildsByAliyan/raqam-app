import { LogoMark } from "@/components/brand/Logo";
import { contact } from "@/config/site";

export default function ContactCTA() {
  return (
    <section className="mx-auto max-w-6xl px-5 pb-20">
      <div className="relative overflow-hidden rounded-[2.5rem] bg-purple px-7 py-14 sm:px-14">
        <LogoMark className="absolute -right-10 -top-6 size-72 text-night/25" />
        <div className="relative max-w-lg">
          <h2 className="text-4xl font-bold tracking-tight">Apni dukaan ke liye aisi app chahiye?</h2>
          <p className="mt-4 text-lg text-tint">Batayein aapka kaam kya hai, phir features tay karte hain.</p>
          <a href={contact.href} className="mt-8 inline-block rounded-full bg-white px-7 py-3.5 font-semibold text-night hover:bg-tint">
            {contact.label}
          </a>
        </div>
      </div>
    </section>
  );
}
