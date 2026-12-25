"use client";

import { useEffect, useRef, useState } from "react";
import Phone from "@/components/phone/Phone";
import { AnalyticsScreen, AssistantScreen, HomeScreen, InvoiceScreen, KhataScreen, StockScreen } from "@/components/phone/Screens";

const items = [
  { title: "Poore din ka khulasa", text: "Aaj ki sale, daily target aur zaroori kaam, sab pehli screen par.", points: ["Ek tap par naya bill", "Haal hi ke invoices"], Screen: HomeScreen },
  { title: "Professional invoice", text: "Items chunein, discount ya tax lagayein aur PDF bill gahak ko bhej dein.", points: ["Paid aur baaki ka filter", "WhatsApp par share"], Screen: InvoiceScreen },
  { title: "Udhaar ka pakka record", text: "Gahak, supplier aur kharchon ka hisaab alag alag aur waazeh.", points: ["Purane udhaar ki nishandahi", "WhatsApp yaad dahani"], Screen: KhataScreen },
  { title: "Stock par mukammal nazar", text: "Kam aur khatam hone wale items foran saamne aa jate hain.", points: ["Barcode se talash", "Item add aur edit"], Screen: StockScreen },
  { title: "Kamai ki wazeh tasveer", text: "Din, hafte aur mahine ki karkardagi ka asaan muqabla.", points: ["Sab se zyada bikne wale items", "PDF report"], Screen: AnalyticsScreen },
  { title: "Sawal poochhiye", text: "Demo assistant udhaar, stock aur sale ke jawab farzi data se deta hai.", points: ["Roman Urdu mein sawal", "Tayyar sawalat"], Screen: AssistantScreen },
];

export default function Showcase() {
  const [active, setActive] = useState(0);
  const refs = useRef<(HTMLDivElement | null)[]>([]);

  useEffect(() => {
    const io = new IntersectionObserver(
      (entries) => entries.forEach((e) => e.isIntersecting && setActive(Number((e.target as HTMLElement).dataset.i))),
      { rootMargin: "-50% 0px -50% 0px" },
    );
    refs.current.forEach((el) => el && io.observe(el));
    return () => io.disconnect();
  }, []);

  const { Screen } = items[active];

  return (
    <section id="app" className="mx-auto max-w-6xl px-5 py-32">
      <h2 data-reveal className="max-w-3xl">Ek app, dukaan ke tamam kaam</h2>

      <div className="mt-10 lg:grid lg:grid-cols-2 lg:gap-16">
        <div>
          {items.map(({ title, text, points, Screen: Small }, i) => (
            <div key={title} data-i={i} ref={(el) => { refs.current[i] = el; }}
              className={`py-12 transition-opacity duration-500 lg:flex lg:min-h-[80vh] lg:flex-col lg:justify-center lg:py-0 ${i === active ? "" : "lg:opacity-15"}`}>
              <h3 className="text-3xl font-bold tracking-tight sm:text-5xl">{title}</h3>
              <p className="mt-4 max-w-md text-lg leading-relaxed text-mute">{text}</p>
              <ul className="mt-6 space-y-3">
                {points.map((p) => (
                  <li key={p} className="flex items-center gap-3 font-medium"><span className="size-2 rounded-full bg-accent" />{p}</li>
                ))}
              </ul>
              <div className="mt-8 flex justify-center lg:hidden"><Phone className="phone-fit"><Small /></Phone></div>
            </div>
          ))}
        </div>

        <div className="hidden lg:block">
          <div className="sticky top-0 flex h-screen items-center justify-center pt-20">
            <div className="glow absolute size-[640px]" />
            <Phone className="phone-fit relative"><div key={active} className="screen-in h-full"><Screen /></div></Phone>
          </div>
        </div>
      </div>
    </section>
  );
}
