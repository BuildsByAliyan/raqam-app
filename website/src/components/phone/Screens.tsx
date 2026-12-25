// App screens ka website version. Sab data farzi hai.
import { LogoMark } from "@/components/brand/Logo";

const Nav = ({ on }: { on: number }) => (
  <div className="absolute inset-x-0 bottom-0 flex justify-around border-t border-white/10 bg-[#0f0f0f] pb-4 pt-3 text-[10px] font-semibold">
    {["HOME", "INVOICE", "KHATA", "MORE"].map((n, i) => (
      <span key={n} className={i === on ? "text-warm" : "text-white/40"}>
        <span className={`mx-auto mb-1 block size-1.5 rounded-full ${i === on ? "bg-warm" : "bg-white/20"}`} />
        {n}
      </span>
    ))}
  </div>
);

const Head = ({ title }: { title: string }) => (
  <p className="px-5 pt-12 font-display text-lg font-bold tracking-wide">{title}</p>
);

const Row = ({ a, b, c, light = false, warn = false }: { a: string; b: string; c: string; light?: boolean; warn?: boolean }) => (
  <div className={`flex items-center gap-3 rounded-2xl p-3 ${light ? "bg-white text-night" : "bg-[#1d1d1d]"}`}>
    <span className={`grid size-9 place-items-center rounded-xl text-xs font-bold ${warn ? "bg-red-500/15 text-red-500" : light ? "bg-accent/20 text-[#9a5200]" : "bg-accent/20 text-warm"}`}>{a[0]}</span>
    <span className="min-w-0 flex-1">
      <span className="block truncate text-[13px] font-semibold">{a}</span>
      <span className="block text-[11px] opacity-50">{b}</span>
    </span>
    <span className={`text-xs font-bold ${warn ? "text-red-500" : ""}`}>{c}</span>
  </div>
);

export function HomeScreen() {
  return (
    <div className="h-full">
      <div className="flex items-center gap-2 px-5 pt-12">
        <span className="grid size-8 place-items-center rounded-full bg-accent text-night"><LogoMark className="size-3.5" /></span>
        <span className="text-sm font-bold">ALIYAN STORE</span>
      </div>
      <div className="relative mx-4 mt-3 overflow-hidden rounded-3xl bg-accent p-5 text-night">
        <LogoMark className="absolute -right-6 -top-6 size-32 text-night/10" />
        <p className="text-[10px] font-bold text-night/70">AAJ KI SALE</p>
        <p className="font-display text-3xl font-bold">PKR 12,540</p>
        <p className="mt-3 w-fit rounded-full bg-night/10 px-3 py-1 text-[10px] font-semibold">62% of daily target</p>
      </div>
      <div className="mt-4 flex justify-around text-[10px] text-white/70">
        {["Udhaar", "Stock", "Barcode", "AI"].map((n) => (
          <span key={n} className="text-center">
            <span className="mb-1 grid size-12 place-items-center rounded-full bg-white font-bold text-night">{n[0]}</span>{n}
          </span>
        ))}
      </div>
      <div className="mt-4 h-full rounded-t-[2rem] bg-[#f8f8f8] p-4 text-night">
        <div className="rounded-full bg-accent py-3 text-center text-sm font-bold text-night">+ NAYA BILL BANAO</div>
        <p className="mb-2 mt-4 text-xs font-bold">Recent invoices</p>
        <div className="space-y-2">
          <Row light a="Ahmed Raza" b="INV-1012" c="3,700" />
          <Row light a="Bilal Traders" b="INV-1011" c="9,600" />
        </div>
      </div>
      <Nav on={0} />
    </div>
  );
}

export function InvoiceScreen() {
  return (
    <div className="h-full">
      <Head title="INVOICES" />
      <div className="mx-4 mt-3 rounded-3xl bg-gradient-to-br from-[#1d1d1d] to-accent/60 p-5">
        <p className="font-display text-2xl font-bold leading-none">HAR BILL,<br />HAR BAAR.</p>
        <p className="mt-2 w-fit rounded-full bg-accent px-2 py-0.5 text-[9px] font-bold text-night">PERFECT INVOICE</p>
      </div>
      <div className="mt-3 flex gap-2 px-4 text-[11px] font-bold">
        {["Sab", "Paid", "Baaki", "Aaj"].map((t, i) => (
          <span key={t} className={`rounded-full px-4 py-1.5 ${i ? "bg-white text-night" : "bg-accent text-night"}`}>{t}</span>
        ))}
      </div>
      <div className="mt-3 space-y-2 px-4">
        <Row a="Ahmed Raza" b="Aaj" c="PKR 3,700" />
        <Row a="Bilal Traders" b="Aaj, udhaar" c="PKR 9,600" />
        <Row a="Sana Bibi" b="Kal" c="PKR 1,560" />
        <Row a="Usman Ali" b="3 din pehle" c="PKR 780" />
      </div>
      <Nav on={1} />
    </div>
  );
}

export function KhataScreen() {
  return (
    <div className="h-full">
      <Head title="KHATA BOOK" />
      <div className="mx-4 mt-3 rounded-3xl bg-accent p-5 text-night">
        <p className="text-[10px] font-bold text-night/70">LENA BAAKI HAI</p>
        <p className="font-display text-3xl font-bold">PKR 11,660</p>
      </div>
      <div className="mx-4 mt-3 grid grid-cols-3 rounded-full bg-[#1d1d1d] p-1 text-center text-[11px] font-bold">
        <span className="rounded-full bg-white py-2 text-night">Udhaar</span><span className="py-2">Supplier</span><span className="py-2">Kharcha</span>
      </div>
      <div className="mt-3 space-y-2 px-4">
        <Row a="Kamran Sheikh" b="4 din se" c="4,200" />
        <Row warn a="Ahmed Raza" b="21 din se" c="6,500" />
        <Row a="Hira Fatima" b="12 din se" c="960" />
      </div>
      <p className="mx-4 mt-4 rounded-full bg-[#25d366] py-3 text-center text-xs font-bold text-night">WhatsApp par yaad dilayein</p>
      <Nav on={2} />
    </div>
  );
}

export function StockScreen() {
  return (
    <div className="h-full bg-[#f8f8f8] text-night">
      <div className="bg-[#0f0f0f] pb-5 text-white">
        <Head title="STOCK" />
        <p className="mx-4 mt-3 rounded-full bg-[#1d1d1d] px-4 py-2.5 text-xs text-white/40">Search products, categories</p>
      </div>
      <p className="mx-4 mt-3 rounded-xl bg-red-100 px-3 py-2 text-[11px] font-semibold text-red-700">1 khatam, 1 kam stock mein hai</p>
      <p className="px-4 pt-3 font-display font-bold">Live warehouse</p>
      <div className="mt-2 space-y-2 px-4">
        <Row light a="Basmati Rice 5kg" b="Grocery" c="9" />
        <Row light a="Cooking Oil 5L" b="Grocery" c="24" />
        <Row light a="Full Cream Milk" b="Dairy" c="45" />
        <Row light warn a="Cheeni 1kg" b="Kam stock" c="3" />
      </div>
      <Nav on={3} />
    </div>
  );
}

export function AnalyticsScreen() {
  return (
    <div className="h-full">
      <Head title="SALES ANALYTICS" />
      <p className="px-5 pt-4 text-[10px] font-bold text-white/50">IS HAFTE</p>
      <p className="px-5 font-display text-4xl font-bold">PKR 48,920</p>
      <div className="mx-4 mt-5 flex h-52 items-end gap-2 rounded-3xl bg-[#1d1d1d] p-4">
        {[40, 62, 35, 78, 55, 100, 70].map((h, i) => (
          <span key={i} style={{ height: `${h}%` }} className={`flex-1 rounded-lg ${h === 100 ? "bg-accent text-night" : "bg-white/15"}`} />
        ))}
      </div>
      <div className="mt-3 space-y-2 px-4">
        <Row a="Top item: Cooking Oil" b="24 bikay" c="76,800" />
        <Row a="Top grahak: Bilal" b="3 bill" c="14,200" />
      </div>
    </div>
  );
}

export function AssistantScreen() {
  return (
    <div className="h-full">
      <Head title="AI ASSISTANT" />
      <p className="px-5 text-[11px] text-white/40">Demo jawab</p>
      <div className="mt-4 space-y-3 px-4 text-[13px] leading-snug">
        <p className="mr-10 rounded-3xl rounded-tl-md bg-accent p-4 text-night">Assalam-u-Alaikum! Apni dukaan ke baare mein poochhein.</p>
        <p className="ml-14 rounded-3xl rounded-tr-md bg-white p-4 text-night">Kis ka udhaar baaki hai?</p>
        <p className="mr-10 rounded-3xl rounded-tl-md bg-[#1d1d1d] p-4">PKR 11,660 lena baaki hai. Sab se purana: Ahmed Raza, 21 din.</p>
      </div>
      <p className="absolute inset-x-4 bottom-5 rounded-full bg-[#1d1d1d] px-4 py-3 text-xs text-white/40">Message likhein</p>
    </div>
  );
}
