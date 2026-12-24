import { LogoMark } from "@/components/brand/Logo";
import { site, whatsappUrl } from "@/config/site";
import PhoneDemo from "./PhoneDemo";

export default function Hero({ apkReady }: { apkReady: boolean }) {
  const btn = "inline-flex justify-center rounded-full px-7 py-3.5 font-semibold transition-colors";
  return (
    <section className="mx-auto grid max-w-6xl items-center gap-14 px-5 py-14 lg:grid-cols-[1.1fr_1fr] lg:py-20">
      <div>
        <p lang="ur" dir="rtl" className="mb-4 w-fit font-urdu text-2xl leading-loose text-tint">
          ہر حساب، ایک ہی جگہ
        </p>
        <h1 className="text-5xl font-bold leading-[1.02] tracking-tight sm:text-7xl">
          Dukaan ka poora hisaab, aapki jeb mein
        </h1>
        <p className="mt-6 max-w-md text-lg leading-relaxed text-mute">
          Bill banayein, udhaar likhein, stock dekhein. Phone demo par khud chala kar dekhein.
        </p>
        <div className="mt-9 flex flex-col gap-3 sm:flex-row">
          {apkReady ? (
            <a href={site.apkUrl} className={`${btn} bg-purple hover:bg-purple/85`}>Android app install karein</a>
          ) : (
            <span className={`${btn} border border-line text-mute`}>Android APK jald aa rahi hai</span>
          )}
          <a href={whatsappUrl || site.repoUrl} className={`${btn} bg-white text-night hover:bg-tint`}>
            {whatsappUrl ? "Aisi app banwayein" : "GitHub par dekhein"}
          </a>
        </div>
      </div>

      <div id="demo" className="relative scroll-mt-24">
        <LogoMark className="absolute left-1/2 top-1/2 size-[min(100%,30rem)] -translate-x-1/2 -translate-y-1/2 text-purple" />
        <PhoneDemo />
      </div>
    </section>
  );
}
