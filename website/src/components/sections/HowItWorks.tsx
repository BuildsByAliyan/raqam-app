const steps = [
  ["Demo chala kar dekhein", "Android app install karein, ya isi website par phone demo chalayein."],
  ["Apni zaroorat batayein", "Dukaan kis cheez ki hai aur app mein kya chahiye, message mein likhein."],
  ["Apni dukaan ki app banwayein", "Naam, rang aur features aapke hisaab se tay honge."],
];

export default function HowItWorks() {
  return (
    <section id="how-it-works" className="mx-auto max-w-6xl scroll-mt-20 px-5 py-20">
      <h2 className="max-w-lg text-4xl font-bold tracking-tight sm:text-5xl">Demo se apni app tak</h2>
      <ol className="mt-12 grid gap-10 md:grid-cols-3">
        {steps.map(([title, text], i) => (
          <li key={title} className="border-t-4 border-purple pt-5">
            <span className="font-display text-5xl font-bold text-purple">{i + 1}</span>
            <h3 className="mt-4 text-xl font-semibold">{title}</h3>
            <p className="mt-2 leading-relaxed text-mute">{text}</p>
          </li>
        ))}
      </ol>
    </section>
  );
}
