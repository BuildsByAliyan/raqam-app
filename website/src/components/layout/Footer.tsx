import Link from "next/link";
import { Logo } from "@/components/brand/Logo";
import { site } from "@/config/site";

const social = [
  ["Portfolio", "https://portfolio-xi-virid-59.vercel.app/"],
  ["LinkedIn", "https://www.linkedin.com/in/aliyan-saleem-02a596378/"],
  ["Instagram", "https://www.instagram.com/creativestudi0.pk_/"],
  ["WhatsApp", "https://wa.me/923700256087"],
];

export default function Footer() {
  return (
    <footer className="overflow-hidden">
      <div className="mx-auto flex max-w-6xl flex-col gap-4 px-5 py-10 sm:flex-row sm:items-center sm:justify-between">
        <Logo />
        <p className="text-sm text-mute">Yeh showcase demo hai. Is mein dikhaya gaya data farzi hai.</p>
        <nav className="flex flex-wrap gap-5 text-sm text-tint">
          <Link href="/contact" className="hover:underline">Rabta</Link>
          <Link href="/privacy-policy" className="hover:underline">Privacy</Link>
          <Link href="/terms" className="hover:underline">Terms</Link>
          <a href={site.repoUrl} className="hover:underline">GitHub</a>
        </nav>
      </div>
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-3 border-t border-white/10 px-5 py-5 text-sm text-mute">
        <p>Design by <span className="font-semibold text-white">Aliyan</span>, Creative Studio</p>
        <nav className="flex flex-wrap gap-5">
          {social.map(([label, href]) => (
            <a key={label} href={href} target="_blank" rel="noreferrer" className="hover:text-accent">{label}</a>
          ))}
        </nav>
      </div>
      <p aria-hidden="true" className="-mb-[3vw] select-none text-center font-display text-[24vw] font-bold leading-none tracking-tighter text-white/5">RAQAM</p>
    </footer>
  );
}
