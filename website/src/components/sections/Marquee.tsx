import { LogoMark } from "@/components/brand/Logo";

const words = ["Naya bill", "Udhaar khata", "Stock", "Barcode scan", "PDF invoice", "Sales analytics", "AI assistant"];

export default function Marquee() {
  return (
    <div className="relative z-10 -rotate-2 scale-105 overflow-hidden bg-accent py-5 text-night" aria-label={words.join(", ")}>
      <div className="marquee flex w-max" aria-hidden="true">
        {[...words, ...words].map((w, i) => (
          <span key={i} className="flex items-center gap-8 pr-8 font-display text-2xl font-bold sm:text-4xl">
            {w}<LogoMark className="size-6 text-night" />
          </span>
        ))}
      </div>
    </div>
  );
}
