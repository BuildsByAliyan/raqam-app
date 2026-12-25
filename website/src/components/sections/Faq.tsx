const faqs = [
  ["Kya yeh asli app hai?", "Yeh showcase demo hai. Screens aur features chalte hain, lekin data farzi hai aur sirf aapke phone mein rehta hai."],
  ["Kya internet ya account chahiye?", "Demo login ke liye server nahi chahiye. WhatsApp jaise bahar ke links ke liye internet lagega."],
  ["Kya meri dukaan ke liye badal sakti hai?", "Ji haan. Naam, rang, features aur asli database aapki zaroorat ke hisaab se tay hote hain."],
  ["AI assistant asli AI hai?", "Demo mein jawab farzi data se bante hain. Asli AI client version mein jora ja sakta hai."],
];

export default function Faq() {
  return (
    <section className="mx-auto max-w-3xl px-5 pb-32">
      <h2 data-reveal>Aam sawal</h2>
      <div className="mt-10">
        {faqs.map(([q, a]) => (
          <details key={q} className="group border-b border-white/15 py-6">
            <summary className="flex cursor-pointer list-none items-center justify-between gap-4 font-display text-xl font-semibold sm:text-2xl">
              {q}<span className="text-3xl text-lilac transition group-open:rotate-45">+</span>
            </summary>
            <p className="mt-3 text-mute">{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}
