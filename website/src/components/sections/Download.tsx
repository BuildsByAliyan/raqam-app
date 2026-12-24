import { demoLogin, site } from "@/config/site";

export default function Download({ apkReady }: { apkReady: boolean }) {
  return (
    <section id="download" className="mx-auto grid max-w-6xl scroll-mt-20 gap-10 px-5 py-20 lg:grid-cols-2">
      <div>
        <h2 className="text-4xl font-bold tracking-tight sm:text-5xl">Android par chala kar dekhein</h2>
        <ol className="mt-8 list-decimal space-y-3 pl-5 text-lg text-white/70 marker:text-purple">
          <li>Android phone par install button dabayein.</li>
          <li>Phone ijazat maange to is browser se install allow karein, baad mein band kar dein.</li>
          <li>App kholein, apna naam likhein aur demo login daalein.</li>
        </ol>
        {apkReady ? (
          <a href={site.apkUrl} className="mt-8 inline-block rounded-full bg-purple px-8 py-4 font-semibold hover:bg-purple/85">
            APK download karein
          </a>
        ) : (
          <p className="mt-8 inline-block rounded-full border border-line px-8 py-4 text-mute">APK jald aa rahi hai</p>
        )}
        <p className="mt-4 text-sm text-mute">iPhone par APK install nahi hoti. Wahan upar wala phone demo chalayein.</p>
      </div>
      <div className="self-center rounded-[2rem] bg-tint p-8 text-night">
        <h3 className="text-2xl font-semibold">Demo login</h3>
        <dl className="mt-5 space-y-4">
          {[["Email", demoLogin.email], ["Password", demoLogin.password]].map(([label, value]) => (
            <div key={label} className="rounded-2xl bg-white px-5 py-4">
              <dt className="text-sm text-night/60">{label}</dt>
              <dd className="select-all break-all font-display text-2xl font-semibold text-purple">{value}</dd>
            </div>
          ))}
        </dl>
        <p className="mt-5 text-sm text-night/70">Yeh sirf demo ke liye hai. App mein apna asli password na likhein.</p>
      </div>
    </section>
  );
}
