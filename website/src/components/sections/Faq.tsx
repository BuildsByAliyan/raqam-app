const faqs = [
  ["Kya yeh mukammal app hai?", "Yeh showcase demo hai. Screens aur features kaam karte hain, magar data farzi hai aur sirf aap ke phone mein rehta hai."],
  ["Kya internet ya account zaroori hai?", "Demo ke liye kisi server ya naye account ki zaroorat nahi. WhatsApp jaise bahar ke links ke liye internet chahiye."],
  ["Kya ise meri dukaan ke mutabiq banaya ja sakta hai?", "Ji bilkul. Naam, rang, features aur asli database aap ke karobar ke mutabiq tayyar kiye jate hain."],
  ["AI assistant asli AI hai?", "Demo mein jawabat farzi data se tayyar hote hain. Asli AI aap ke version mein shamil kiya ja sakta hai."],
];

export default function Faq() {
  return (
    <section className="mx-auto max-w-3xl px-5 pb-32">
      <h2 data-reveal>Aksar poochay jane wale sawal</h2>
      <div className="mt-10">
        {faqs.map(([q, a]) => (
          <details key={q} className="group border-b border-white/15 py-6">
            <summary className="flex cursor-pointer list-none items-center justify-between gap-4 font-display text-xl font-semibold sm:text-2xl">
              {q}<span className="text-3xl text-warm transition group-open:rotate-45">+</span>
            </summary>
            <p className="mt-3 text-mute">{a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}
