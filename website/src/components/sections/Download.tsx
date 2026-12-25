import Copy from "@/components/ui/Copy";
import { demoLogin, site } from "@/config/site";

const steps = [
  ["App download karein", "Apne Android phone se neeche diye gaye button par tap karein."],
  ["Installation ki ijazat dein", "Phone poochay to browser ko ijazat dein. Install ke baad setting band kar sakte hain."],
  ["Login karein", "Demo ki tafseel pehle se darj hoti hai. Sirf Login par tap karein."],
];

export default function Download({ apkReady }: { apkReady: boolean }) {
  return (
    <section id="download" className="mx-auto max-w-6xl px-5 py-32">
      <h2 data-reveal className="max-w-3xl">Apne phone par azma kar dekhiye</h2>
      <div className="mt-14 grid gap-12 lg:grid-cols-2">
        <div>
          <ol className="relative space-y-10 border-l border-white/15 pl-10">
            {steps.map(([t, x], i) => (
              <li key={t} data-reveal={i * 0.1} className="relative">
                <span className="absolute -left-[3.65rem] grid size-9 place-items-center rounded-full bg-accent font-bold text-night">{i + 1}</span>
                <h3 className="text-2xl font-semibold">{t}</h3>
                <p className="mt-1 text-mute">{x}</p>
              </li>
            ))}
          </ol>
          {apkReady ? (
            <a href={site.apkUrl} className="mt-12 inline-block rounded-full bg-accent px-10 py-5 text-lg font-semibold transition hover:-translate-y-1 text-night">APK download karein</a>
          ) : (
            <p className="mt-12 inline-block rounded-full border border-line px-10 py-5 text-mute">APK jald aa rahi hai</p>
          )}
          <p className="mt-4 text-sm text-mute">iPhone par APK install nahi hoti. Wahan upar screens dekhein.</p>
        </div>
        <div data-reveal className="self-start rounded-[2.5rem] bg-accent p-8 sm:p-10 text-night">
          <h3 className="mb-6 text-3xl font-bold">Demo login</h3>
          <div className="space-y-3">
            <Copy label="Email" value={demoLogin.email} />
            <Copy label="Password" value={demoLogin.password} />
          </div>
          <p className="mt-6 text-sm text-night/75">SMS code 123456 aur password reset code 1234 hai. Demo mein apna asli password istemal na karein.</p>
        </div>
      </div>
    </section>
  );
}
