"use client";

import { useState } from "react";

export default function Copy({ label, value }: { label: string; value: string }) {
  const [done, setDone] = useState(false);
  return (
    <div className="flex items-center justify-between gap-3 rounded-2xl bg-night/10 px-5 py-4">
      <div className="min-w-0">
        <p className="text-sm text-night/70">{label}</p>
        <p className="select-all break-all font-display text-xl font-semibold sm:text-2xl">{value}</p>
      </div>
      <button type="button" className="rounded-full bg-night px-4 py-2 text-sm font-semibold text-white"
        onClick={() => navigator.clipboard?.writeText(value).then(() => { setDone(true); setTimeout(() => setDone(false), 1500); })}>
        {done ? "Copied" : "Copy"}
      </button>
    </div>
  );
}
