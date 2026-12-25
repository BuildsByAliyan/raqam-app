import Link from "next/link";
import { Logo } from "@/components/brand/Logo";
import { site } from "@/config/site";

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
      <p aria-hidden="true" className="-mb-[3vw] select-none text-center font-display text-[24vw] font-bold leading-none tracking-tighter text-white/5">RAQAM</p>
    </footer>
  );
}
