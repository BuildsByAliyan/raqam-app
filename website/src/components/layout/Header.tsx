"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { Logo } from "@/components/brand/Logo";
import { site, whatsappUrl } from "@/config/site";

const links = [
  { label: "App", href: "/#app" },
  { label: "Features", href: "/#features" },
  { label: "Download", href: "/#download" },
  { label: "Rabta", href: "/contact" },
  { label: "GitHub", href: site.repoUrl },
  ...(whatsappUrl ? [{ label: "WhatsApp", href: whatsappUrl }] : []),
];

export default function Header() {
  const [open, setOpen] = useState(false);

  useEffect(() => {
    if (!open) return;
    const esc = (e: KeyboardEvent) => e.key === "Escape" && setOpen(false);
    const wide = window.matchMedia("(min-width: 768px)");
    const close = () => setOpen(false);
    document.documentElement.classList.add("menu-open");
    addEventListener("keydown", esc);
    wide.addEventListener("change", close);
    return () => {
      document.documentElement.classList.remove("menu-open");
      removeEventListener("keydown", esc);
      wide.removeEventListener("change", close);
    };
  }, [open]);

  const bar = "absolute left-3 h-0.5 rounded-full bg-current transition-all duration-500 ease-[cubic-bezier(.7,0,.2,1)]";

  return (
    <header className="sticky top-0 z-40 h-20">
      <nav className="relative z-10 mx-3 flex h-16 max-w-6xl translate-y-2 items-center justify-between rounded-full border border-white/10 bg-night/95 pl-6 pr-2 shadow-2xl shadow-black/30 sm:mx-auto sm:w-[calc(100%-2.5rem)]">
        <Link href="/" aria-label="RAQAM home" onClick={() => setOpen(false)}><Logo /></Link>
        <ul className="hidden items-center gap-1 md:flex">
          {links.map((l) => (
            <li key={l.label}>
              <a href={l.href} className="rounded-full px-4 py-2 text-mute transition hover:bg-white/10 hover:text-white">{l.label}</a>
            </li>
          ))}
          <li><Link href="/#download" className="ml-3 block rounded-full bg-accent px-6 py-3 font-semibold text-night transition hover:bg-white">App azmaiye</Link></li>
        </ul>
        <button type="button" className={`relative size-12 rounded-full transition-colors md:hidden ${open ? "bg-accent text-night" : "bg-white/10"}`}
          aria-expanded={open} aria-controls="menu" aria-label={open ? "Menu band karein" : "Menu kholein"} onClick={() => setOpen(!open)}>
          <span className={`${bar} ${open ? "top-[23px] w-6 rotate-45" : "top-4 w-6"}`} />
          <span className={`${bar} top-[23px] ${open ? "w-0 opacity-0" : "w-4"}`} />
          <span className={`${bar} ${open ? "top-[23px] w-6 -rotate-45" : "top-[30px] w-6"}`} />
        </button>
      </nav>

      <div id="menu" data-lenis-prevent inert={!open}
        className={`fixed inset-0 flex flex-col overflow-y-auto bg-accent px-6 pb-8 pt-28 text-night transition-[clip-path,visibility] duration-700 ease-[cubic-bezier(.7,0,.2,1)] md:hidden ${open ? "visible [clip-path:circle(150%_at_calc(100%-44px)_40px)]" : "invisible [clip-path:circle(0%_at_calc(100%-44px)_40px)]"}`}>
        <ul>
          {links.map((l, i) => (
            <li key={l.label} className="overflow-hidden border-b border-night/15">
              <a href={l.href} onClick={() => setOpen(false)} style={{ transitionDelay: open ? `${200 + i * 70}ms` : "0ms" }}
                className={`block py-3 font-display text-4xl font-bold transition duration-500 ${open ? "translate-y-0" : "translate-y-full"}`}>
                {l.label}
              </a>
            </li>
          ))}
        </ul>
        <Link href="/#download" onClick={() => setOpen(false)} className="mt-auto block rounded-full bg-night py-5 text-center text-lg font-semibold text-white">App azmaiye</Link>
      </div>
    </header>
  );
}
