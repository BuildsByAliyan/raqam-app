"use client";

import Link from "next/link";
import { useState } from "react";
import { Menu, X } from "lucide-react";
import { Logo } from "@/components/brand/Logo";
import { site, whatsappUrl } from "@/config/site";

const links = [
  { label: "Demo", href: "/#demo" },
  { label: "Download", href: "/#download" },
  { label: "Features", href: "/#features" },
  { label: "Rabta", href: "/contact" },
  { label: "GitHub", href: site.repoUrl },
  ...(whatsappUrl ? [{ label: "WhatsApp", href: whatsappUrl }] : []),
];

export default function Header() {
  const [open, setOpen] = useState(false);
  return (
    <header className="sticky top-0 z-40 border-b border-white/10 bg-night/90 backdrop-blur">
      <nav className="mx-auto flex h-18 max-w-6xl items-center justify-between px-5">
        <Link href="/" aria-label="RAQAM home"><Logo /></Link>
        <ul className="hidden gap-8 text-mute sm:flex">
          {links.map((l) => (
            <li key={l.label}><a href={l.href} className="hover:text-white">{l.label}</a></li>
          ))}
        </ul>
        <button type="button" className="p-2 sm:hidden" aria-expanded={open}
          aria-label={open ? "Menu band karein" : "Menu kholein"} onClick={() => setOpen(!open)}>
          {open ? <X /> : <Menu />}
        </button>
      </nav>
      {open && (
        <ul className="border-t border-white/10 px-5 py-2 sm:hidden">
          {links.map((l) => (
            <li key={l.label}>
              <a href={l.href} className="block py-3" onClick={() => setOpen(false)}>{l.label}</a>
            </li>
          ))}
        </ul>
      )}
    </header>
  );
}
