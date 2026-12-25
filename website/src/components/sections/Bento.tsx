import { LogoMark } from "@/components/brand/Logo";

const card = "relative flex flex-col overflow-hidden rounded-[2.25rem] p-7 sm:p-9";
const h3 = "text-3xl font-bold";

const bill = [["Basmati Rice 5kg", "2", "3,700"], ["Cooking Oil 5L", "1", "3,200"], ["Full Cream Milk", "6", "1,680"]];

export default function Bento() {
  return (
    <section id="features" className="rounded-[3rem] bg-tint py-28 text-night">
      <div className="mx-auto max-w-6xl px-5">
        <h2 data-reveal className="max-w-3xl">Har kaam asaan, har hisaab saaf</h2>
        <div className="mt-14 grid gap-5 md:grid-cols-6">
          <div data-reveal className={`${card} bg-night text-white md:col-span-3 lg:col-span-4`}>
            <div className="flex flex-wrap items-start justify-between gap-4">
              <div>
                <h3 className={h3}>Sales ek nazar mein</h3>
                <p className="mt-2 text-mute">Behtareen aur kamzor din foran pehchaniye.</p>
              </div>
              <p className="text-right font-display text-3xl font-bold">PKR 48,920<span className="block font-sans text-sm font-normal text-mute">Is hafte, demo data</span></p>
            </div>
            <div className="mt-10 flex h-56 grow items-end gap-2 sm:gap-3">
              {[["Peer", 40], ["Mangal", 62], ["Budh", 45], ["Jumeraat", 76], ["Juma", 56], ["Hafta", 100], ["Itwaar", 70]].map(([d, h], i) => (
                <span key={d} className="flex h-full flex-1 flex-col justify-end gap-2 text-center text-[10px] text-mute sm:text-xs">
                  <span data-grow={i * 0.06} style={{ height: `${h}%` }} className={`rounded-xl ${h === 100 ? "bg-accent" : "bg-white/12"}`} />
                  <span className="truncate">{d}</span>
                </span>
              ))}
            </div>
          </div>

          <div data-reveal="0.1" className={`${card} bg-accent pb-0! md:col-span-3 lg:col-span-2`}>
            <h3 className={h3}>PDF invoice</h3>
            <p className="mt-2 text-night/75">Dukaan ke naam ke sath, print ya share.</p>
            <div className="mx-auto mt-8 w-full max-w-72 grow rotate-2 rounded-t-2xl bg-white p-5 text-xs shadow-2xl shadow-black/30">
              <div className="flex items-center justify-between">
                <span className="flex items-center gap-2 font-bold"><LogoMark className="size-4 text-accent" />Aliyan Store</span>
                <span className="text-night/50">INV-1012</span>
              </div>
              <ul className="mt-4 border-t border-dashed border-night/20">
                {bill.map(([n, q, a]) => (
                  <li key={n} className="flex justify-between gap-2 border-b border-dashed border-night/20 py-2.5">
                    <span className="truncate">{n} × {q}</span><span className="font-semibold">{a}</span>
                  </li>
                ))}
              </ul>
              <p className="mt-3 flex justify-between pb-5 font-display text-lg font-bold"><span>Total</span><span>PKR 8,580</span></p>
            </div>
          </div>

          <div data-reveal className={`${card} bg-white md:col-span-2`}>
            <h3 className={h3}>Barcode scan</h3>
            <p className="mt-2 text-night/60">Camera se item foran talash karein.</p>
            <div className="relative mt-8 flex h-28 items-stretch gap-1" aria-hidden="true">
              {[3, 1, 2, 4, 1, 1, 3, 2, 1, 4, 2, 1, 3, 1, 2].map((w, i) => <span key={i} style={{ flex: w }} className={i % 2 ? "" : "bg-night"} />)}
              <span className="scan absolute -inset-x-2 top-0 h-1 rounded-full bg-accent shadow-[0_0_20px_#f7931e]" />
            </div>
            <p className="mt-5 flex justify-between rounded-2xl bg-night/5 px-4 py-3 text-sm font-semibold"><span>Cooking Oil 5L</span><span>PKR 3,200</span></p>
          </div>

          <div data-reveal="0.1" className={`${card} bg-soft text-white md:col-span-2`}>
            <h3 className={h3}>Security center</h3>
            <p className="mt-2 text-mute">Account ki hifazat aap ke ikhtiyar mein.</p>
            <ul className="mt-8 space-y-3 text-sm">
              {["Password tabdeel karein", "Do marhala tasdeeq", "Login alerts"].map((s) => (
                <li key={s} className="flex items-center justify-between rounded-2xl bg-white/5 px-4 py-3.5">
                  {s}<span className="flex h-5 w-9 justify-end rounded-full bg-accent p-0.5"><span className="size-4 rounded-full bg-night" /></span>
                </li>
              ))}
            </ul>
          </div>

          <div data-reveal="0.2" className={`${card} bg-white md:col-span-2`}>
            <h3 className={h3}>Aap ki apni pehchan</h3>
            <p className="mt-2 text-night/60">Profile, pata aur invoice settings khud badlein.</p>
            <div className="mt-8 rounded-2xl bg-night p-5 text-white">
              <span className="grid size-11 place-items-center rounded-full bg-accent text-night"><LogoMark className="size-5" /></span>
              <p className="mt-4 font-display text-lg font-bold">Aliyan General Store</p>
              <p className="text-sm text-mute">Main Bazaar, Karachi</p>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
