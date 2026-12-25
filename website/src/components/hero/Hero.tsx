import Phone from "@/components/phone/Phone";
import { HomeScreen, KhataScreen, StockScreen } from "@/components/phone/Screens";
import { site } from "@/config/site";

const d = (s: number) => ({ "--d": `calc(var(--intro) + ${s}s)` }) as React.CSSProperties;

export default function Hero({ apkReady }: { apkReady: boolean }) {
  const btn = "inline-flex items-center justify-center rounded-full px-8 py-4 font-semibold transition duration-300 hover:-translate-y-1";
  return (
    <section className="relative -mt-20 overflow-hidden pt-36">
      <div className="grid-bg absolute inset-0" />
      <div data-speed="30" className="glow absolute left-1/2 top-64 h-[800px] w-[1100px] -translate-x-1/2" />

      <div className="relative mx-auto max-w-6xl px-5 text-center">
        <p lang="ur" dir="rtl" style={d(0)} className="rise font-urdu text-2xl leading-loose text-tint">ہر حساب، ایک ہی جگہ</p>
        <h1 className="mt-2 text-[clamp(2.6rem,8.4vw,7rem)] font-bold leading-[0.92] tracking-[-0.045em]">
          <span className="line"><span style={d(0.05)}>Dukaan ka har hisaab,</span></span>
          <span className="line"><span style={d(0.18)}>ek hi app mein</span></span>
        </h1>
        <p style={d(0.35)} className="rise mx-auto mt-7 max-w-xl text-lg text-mute sm:text-xl">
          Billing, udhaar khata, stock aur sales reports, sab aap ke phone par. Demo data ke sath mukammal app khud azma kar dekhiye.
        </p>
        <div style={d(0.45)} className="rise mt-9 flex flex-col justify-center gap-3 sm:flex-row">
          <a href={apkReady ? site.apkUrl : "#download"} className={`${btn} bg-accent text-night shadow-[0_0_50px_-8px_#f7931e]`}>
            {apkReady ? "Android app download karein" : "Android app ki tafseel"}
          </a>
          <a href="#app" className={`${btn} border border-white/20 hover:bg-white hover:text-night`}>App ki screens dekhiye</a>
        </div>
      </div>

      <div style={d(0.5)} className="rise relative mx-auto mt-16 flex h-[520px] max-w-6xl justify-center sm:h-[600px]">
        <div data-speed="-14" className="absolute left-[6%] top-16 hidden lg:block">
          <Phone className="-rotate-12"><KhataScreen /></Phone>
        </div>
        <div data-speed="-14" className="absolute right-[6%] top-16 hidden lg:block">
          <Phone className="rotate-12"><StockScreen /></Phone>
        </div>
        <div data-speed="-6" className="relative z-10">
          <Phone><HomeScreen /></Phone>
        </div>
        <div className="float absolute left-[calc(50%-13rem)] top-44 z-20 hidden rounded-2xl bg-white px-5 py-3 text-night shadow-2xl sm:block">
          <p className="text-xs text-night/60">Udhaar wasool</p><p className="font-display text-xl font-bold text-[#9a5200]">+ PKR 4,200</p>
        </div>
        <div className="float absolute right-[calc(50%-14rem)] top-80 z-20 hidden rounded-2xl bg-accent px-5 py-3 shadow-2xl [animation-delay:-3s] sm:block text-night">
          <p className="text-xs text-night/70">Stock alert</p><p className="font-display text-xl font-bold">Cheeni: 3 bachay</p>
        </div>
        <div className="absolute inset-x-0 bottom-0 z-30 h-40 bg-gradient-to-t from-night to-transparent" />
      </div>
    </section>
  );
}
