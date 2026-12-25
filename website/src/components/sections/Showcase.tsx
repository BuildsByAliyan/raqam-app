"use client";

import { useEffect, useRef, useState } from "react";
import Phone from "@/components/phone/Phone";
import { AnalyticsScreen, AssistantScreen, HomeScreen, InvoiceScreen, KhataScreen, StockScreen } from "@/components/phone/Screens";

const items = [
  { title: "Home par poora din", text: "Aaj ki sale, daily target aur har zaroori kaam ek tap par.", Screen: HomeScreen },
  { title: "Bill jo professional lagay", text: "Item chunein, discount ya tax lagayein, PDF banayein aur WhatsApp par bhejein.", Screen: InvoiceScreen },
  { title: "Udhaar kabhi na bhoolein", text: "Grahak, supplier aur kharcha alag alag. Yaad dahani ek button se.", Screen: KhataScreen },
  { title: "Stock aapki nazar mein", text: "Kam aur khatam items foran dikhte hain. Barcode se item dhoondein.", Screen: StockScreen },
  { title: "Kamai ka asli andaza", text: "Din, hafte aur mahine ka muqabla, saath PDF report.", Screen: AnalyticsScreen },
  { title: "Sawal poochhein", text: "Demo assistant farzi data se udhaar, stock aur sale ka jawab deta hai.", Screen: AssistantScreen },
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
      <h2 data-reveal className="max-w-3xl">Ek app, dukaan ke saare kaam</h2>

      <div className="mt-10 lg:grid lg:grid-cols-2 lg:gap-16">
        <div>
          {items.map(({ title, text, Screen: Small }, i) => (
            <div key={title} data-i={i} ref={(el) => { refs.current[i] = el; }}
              className={`py-12 transition-opacity duration-500 lg:flex lg:min-h-[75vh] lg:flex-col lg:justify-center lg:py-0 ${i === active ? "" : "lg:opacity-20"}`}>
              <h3 className="text-3xl font-bold tracking-tight sm:text-5xl">{title}</h3>
              <p className="mt-4 max-w-md text-lg leading-relaxed text-mute">{text}</p>
              <div className="mt-8 flex justify-center lg:hidden"><Phone><Small /></Phone></div>
            </div>
          ))}
        </div>

        <div className="hidden lg:block">
          <div className="sticky top-0 flex h-screen items-center justify-center">
            <div className="glow absolute size-[640px]" />
            <Phone className="relative"><div key={active} className="screen-in h-full"><Screen /></div></Phone>
          </div>
        </div>
      </div>
    </section>
  );
}
