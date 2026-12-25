import { LogoMark } from "@/components/brand/Logo";

const card = "relative overflow-hidden rounded-[2.5rem] p-8 sm:p-10";

export default function Bento() {
  return (
    <section id="features" className="rounded-[3rem] bg-tint py-32 text-night">
      <div className="mx-auto max-w-6xl px-5">
        <h2 data-reveal className="max-w-3xl">Chhoti cheezein jo din aasan karti hain</h2>
        <div className="mt-14 grid gap-5 md:grid-cols-6">
          <div data-reveal className={`${card} bg-night text-white md:col-span-4`}>
            <h3 className="text-3xl font-bold">Sales ek nazar mein</h3>
            <p className="mt-2 text-mute">Kaunsa din acha gaya, chart khud bata deta hai.</p>
            <div className="mt-10 flex h-44 items-end gap-3">
              {[35, 58, 42, 75, 50, 100, 66, 88].map((h, i) => (
                <span key={i} data-grow={i * 0.06} style={{ height: `${h}%` }} className={`flex-1 rounded-xl ${h === 100 ? "bg-purple" : "bg-white/12"}`} />
              ))}
            </div>
          </div>
          <div data-reveal="0.1" className={`${card} bg-purple text-white md:col-span-2`}>
            <LogoMark className="absolute -bottom-10 -right-10 size-56 text-night/30" />
            <h3 className="text-3xl font-bold">PDF bill</h3>
            <p className="mt-2 text-tint">Dukaan ke naam ke sath, print ya share.</p>
          </div>
          <div data-reveal className={`${card} bg-white md:col-span-2`}>
            <h3 className="text-3xl font-bold">Barcode scan</h3>
            <p className="mt-2 text-night/60">Camera se item dhoondein.</p>
            <div className="mt-8 flex h-24 items-stretch gap-1" aria-hidden="true">
              {[3, 1, 2, 4, 1, 1, 3, 2, 1, 4, 2, 1, 3, 1, 2].map((w, i) => <span key={i} style={{ flex: w }} className={i % 2 ? "" : "bg-night"} />)}
            </div>
          </div>
          <div data-reveal="0.1" className={`${card} bg-soft text-white md:col-span-2`}>
            <h3 className="text-3xl font-bold">Security center</h3>
            <p className="mt-2 text-mute">Password, 2FA aur session ki settings.</p>
            <div className="mt-8 flex gap-3" aria-hidden="true">
              {[1, 2, 3, 4].map((n) => <span key={n} className="float size-10 rounded-full bg-purple" style={{ animationDelay: `${-n * 0.4}s` }} />)}
            </div>
          </div>
          <div data-reveal="0.2" className={`${card} bg-white md:col-span-2`}>
            <h3 className="text-3xl font-bold">Aapki dukaan, aapka naam</h3>
            <p className="mt-2 text-night/60">Profile, address aur invoice settings khud badlein.</p>
            <p className="mt-8 font-urdu text-3xl leading-loose text-purple" lang="ur" dir="rtl">آپ کی دکان</p>
          </div>
        </div>
      </div>
    </section>
  );
}
