"use client";

import { useState } from "react";

// App ke design ka preview. Sab data farzi hai.
const screens = [
  {
    id: "bill", tab: "Bill", title: "Bill chand taps mein",
    text: "Item chunein, miqdaar likhein, total khud ban jata hai. Naqad ya udhaar, dono.",
    head: "Naya bill", label: "Kul raqam", value: "Rs 2,340",
    rows: [["Cheeni 5 kg", "Rs 750"], ["Ghee 2 kg", "Rs 1,190"], ["Chai patti", "Rs 400"]],
  },
  {
    id: "udhaar", tab: "Udhaar", title: "Kis se kitna lena hai",
    text: "Har grahak ka apna khata. Wasooli likhein to baaki raqam foran badal jati hai.",
    head: "Udhaar khata", label: "Lena baaki hai", value: "Rs 18,010",
    rows: [["Ahmed Raza", "Rs 4,200"], ["Bilal Traders", "Rs 12,850"], ["Sana Bibi", "Rs 960"]],
  },
  {
    id: "stock", tab: "Stock", title: "Maal khatam hone se pehle pata",
    text: "Har item ki ginti saamne. Jo kam ho raha ho, woh upar nazar aata hai.",
    head: "Stock", label: "Kam stock wale items", value: "3",
    rows: [["Doodh pack", "4 bache"], ["Sabun", "6 bache"], ["Aata 10 kg", "2 bache"]],
  },
  {
    id: "report", tab: "Report", title: "Din ka hisaab ek nazar mein",
    text: "Aaj ki sale, kharcha aur bachat ek hi screen par.",
    head: "Aaj ki report", label: "Aaj ki sale", value: "Rs 36,450",
    rows: [["Naqad", "Rs 29,100"], ["Udhaar", "Rs 7,350"], ["Kharcha", "Rs 3,200"]],
  },
];

export default function Screens() {
  const [active, setActive] = useState(screens[0]);
  return (
    <section id="features" className="scroll-mt-20 bg-tint py-20 text-night">
      <div className="mx-auto grid max-w-6xl items-center gap-12 px-5 lg:grid-cols-2">
        <div>
          <h2 className="text-4xl font-bold tracking-tight sm:text-5xl">App mein kya hoga</h2>
          <div className="mt-8 flex flex-wrap gap-2" role="group" aria-label="Screen chunein">
            {screens.map((s) => (
              <button key={s.id} type="button" aria-pressed={s.id === active.id} onClick={() => setActive(s)}
                className="rounded-full border border-night/20 px-6 py-2.5 font-semibold aria-pressed:border-purple aria-pressed:bg-purple aria-pressed:text-white">
                {s.tab}
              </button>
            ))}
          </div>
          <div aria-live="polite" className="mt-8 min-h-36">
            <h3 className="text-2xl font-semibold">{active.title}</h3>
            <p className="mt-3 max-w-md text-lg leading-relaxed text-night/70">{active.text}</p>
          </div>
          <p className="text-sm text-night/60">Yeh preview hai. Poora tajurba Android demo app mein milega.</p>
        </div>

        <div className="mx-auto w-full max-w-[300px] rounded-[2.75rem] border-8 border-tile bg-night p-4 text-white shadow-2xl shadow-night/30">
          <div className="mx-auto mb-5 h-5 w-24 rounded-full bg-tile" />
          <p className="font-display text-lg font-semibold">{active.head}</p>
          <div className="mt-3 rounded-3xl bg-purple p-5">
            <p className="text-sm text-tint">{active.label}</p>
            <p className="font-display text-4xl font-bold tabular-nums">{active.value}</p>
          </div>
          <ul className="mt-3 space-y-2 pb-4">
            {active.rows.map(([name, val]) => (
              <li key={name} className="flex justify-between rounded-2xl bg-tile px-4 py-4 text-sm">
                <span>{name}</span><span className="tabular-nums text-tint">{val}</span>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </section>
  );
}
