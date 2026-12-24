"use client";

import { useState } from "react";

// Sab naam aur raqam farzi hain.
const start = [
  { id: 1, name: "Ahmed Raza", amount: 4200 },
  { id: 2, name: "Bilal Traders", amount: 12850 },
  { id: 3, name: "Sana Bibi", amount: 960 },
];
const rs = (n: number) => `Rs ${n.toLocaleString("en-PK")}`;

export default function PhoneDemo() {
  const [khata, setKhata] = useState(start);
  const total = khata.reduce((sum, c) => sum + c.amount, 0);

  return (
    <div className="relative mx-auto w-full max-w-[300px] rounded-[2.75rem] border-8 border-tile bg-night p-4 shadow-2xl shadow-black">
      <div className="mx-auto mb-5 h-5 w-24 rounded-full bg-tile" />
      <div className="flex items-center justify-between">
        <h2 className="text-lg font-semibold">Udhaar khata</h2>
        <span className="rounded-full bg-tint px-2.5 py-0.5 text-xs font-semibold text-purple">Demo</span>
      </div>
      <div className="mt-3 rounded-3xl bg-purple p-5">
        <p className="text-sm text-tint">Lena baaki hai</p>
        <p className="font-display text-4xl font-bold tabular-nums" aria-live="polite">{rs(total)}</p>
      </div>
      <ul className="mt-3 min-h-52 space-y-2">
        {khata.map((c) => (
          <li key={c.id} className="flex items-center justify-between rounded-2xl bg-tile py-2.5 pl-4 pr-2.5">
            <span>
              <span className="block text-sm font-medium">{c.name}</span>
              <span className="text-sm tabular-nums text-mute">{rs(c.amount)}</span>
            </span>
            <button type="button" onClick={() => setKhata(khata.filter((x) => x.id !== c.id))}
              className="rounded-full border border-line px-3 py-1.5 text-xs font-semibold hover:border-tint">
              Wasool
            </button>
          </li>
        ))}
        {khata.length === 0 && (
          <li className="px-4 py-10 text-center text-sm text-mute">Sab udhaar wasool ho gaya.</li>
        )}
      </ul>
      <button type="button" onClick={() => setKhata(start)}
        className="mt-3 w-full rounded-full bg-soft py-3 text-sm font-semibold hover:bg-tile">
        Demo dobara shuru karein
      </button>
    </div>
  );
}
