// App ki screens ka website version: layout aur icons Flutter code ke mutabiq. Sab data farzi hai.
import { icons } from "./icons";

const Icon = ({ n, className = "size-5" }: { n: keyof typeof icons; className?: string }) => (
  <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" className={`shrink-0 ${className}`} dangerouslySetInnerHTML={{ __html: icons[n] }} />
);

const Nav = ({ on }: { on: number }) => (
  <div className="absolute inset-x-0 bottom-0 flex rounded-t-3xl bg-[#0f0f0f] pb-3 pt-3 text-[9px] font-bold tracking-wide shadow-[0_-4px_20px_rgb(0_0_0/.35)]">
    {([["home", "HOME"], ["receipt", "INVOICE"], ["book", "KHATA"], ["more", "MORE"]] as const).map(([i, label], x) => (
      <span key={label} className={`flex flex-1 flex-col items-center gap-1 ${x === on ? "text-accent" : "text-[#6b6b6b]"}`}>
        <Icon n={i} />{label}
      </span>
    ))}
  </div>
);

const Head = ({ title }: { title: string }) => (
  <div className="flex items-center gap-3 px-4 pt-12">
    <Icon n="back" className="size-4" />
    <p className="font-display text-base font-bold tracking-wide">{title}</p>
  </div>
);

const Row = ({ a, b, c, tag, warn = false, light = false }: { a: string; b: string; c: string; tag?: "PAID" | "BAAKI"; warn?: boolean; light?: boolean }) => (
  <div className={`flex items-center gap-3 ${light ? "text-night" : "rounded-2xl bg-[#1d1d1d] p-3"}`}>
    <span className={`grid size-9 place-items-center rounded-full ${light ? "bg-[#f1f1f1] text-[#1a1206]" : "bg-white/10"}`}><Icon n="person" className="size-[18px]" /></span>
    <span className="min-w-0 flex-1">
      <span className="block truncate text-xs font-semibold">{a}</span>
      <span className="block text-[10px] opacity-50">{b}</span>
    </span>
    <span className="text-right">
      <span className={`block text-xs font-bold ${warn ? "text-[#ff4444]" : ""}`}>{c}</span>
      {tag && <span className={`rounded-full px-2 text-[8px] font-bold ${tag === "PAID" ? "bg-accent/15 text-[#c26d00]" : "bg-red-500/10 text-red-500"}`}>{tag}</span>}
    </span>
  </div>
);

export function HomeScreen() {
  return (
    <div className="h-full">
      <div className="flex items-center gap-2 px-4 pt-11">
        <Icon n="menu" />
        <span className="grid size-7 place-items-center rounded-full bg-[#1d1d1d] text-[9px] font-bold ring-1 ring-white/20">AG</span>
        <span className="flex-1 leading-tight">
          <span className="flex items-center text-[13px] font-bold">Aliyan Store<Icon n="down" className="size-4" /></span>
          <span className="block text-[10px] text-[#9a9a9a]">Hi</span>
        </span>
        <span className="relative"><Icon n="bell" /><span className="absolute right-0 top-0 size-1.5 rounded-full bg-[#ff4d4d]" /></span>
        <Icon n="logout" className="ml-2 size-[18px]" />
      </div>

      <div className="relative mx-4 mt-3 flex h-36 flex-col justify-between overflow-hidden rounded-[1.75rem] bg-gradient-to-br from-[#f1b56e] to-[#e98c1f] p-4 text-[#1a1206]">
        <Icon n="add" className="absolute -right-8 -top-8 size-36 text-[#d97a0b]/45" />
        <Icon n="add" className="absolute -right-8 -top-8 size-36 rotate-45 text-[#d97a0b]/45" />
        <div className="relative">
          <p className="text-[10px] font-bold tracking-widest text-[#633a0a]">AAJ KI SALE</p>
          <p className="mt-1 flex items-center gap-2"><span className="text-sm font-extrabold">PKR <b className="text-3xl font-black">12,540</b></span><span className="rounded-full bg-[#1a1206]/10 p-1"><Icon n="eye" className="size-3" /></span></p>
        </div>
        <p className="relative flex items-center gap-2 text-[10px]">
          <span className="flex items-center gap-0.5 rounded-full bg-[#1a1206] px-2 py-1 font-bold text-accent"><Icon n="up" className="size-3" />62%</span>
          <span className="flex-1 text-[#1a1206]/60">of daily target</span>
          <span className="text-xs font-black italic">RAQAM</span>
        </p>
      </div>

      <div className="mt-3 grid grid-cols-4 text-center text-[9px] font-semibold text-[#e0e0e0]">
        {([["book", "Udhaar", true], ["box", "Stock", true], ["scan", "Barcode", false], ["spark", "AI Assistant", false]] as const).map(([i, n, dot]) => (
          <span key={n} className="flex flex-col items-center gap-1.5">
            <span className="relative grid size-12 place-items-center rounded-full bg-[#f8f8f8] text-[#1a1206]">
              <Icon n={i} />{dot && <span className="absolute -right-0.5 -top-0.5 size-2.5 rounded-full border-2 border-[#0f0f0f] bg-[#ff4d4d]" />}
            </span>{n}
          </span>
        ))}
      </div>

      <div className="mt-3 h-full rounded-t-[1.75rem] bg-[#f8f8f8] p-4 text-night">
        <div className="flex items-center justify-center gap-1.5 rounded-xl bg-accent py-3 text-xs font-extrabold tracking-wider"><Icon n="add" className="size-4" />NAYA BILL BANAO</div>
        <div className="mt-2 flex items-center justify-center gap-2 rounded-xl border border-night/10 bg-white py-2.5 text-xs font-semibold">
          <span className="rounded-md bg-night p-0.5 text-accent"><Icon n="add" className="size-3" /></span>Item Add Karo
        </div>
        <p className="mb-3 mt-3 flex items-center justify-between text-[13px] font-bold">Recent Invoices<span className="flex items-center gap-1 text-[10px] text-[#c26d00]">Sab Dekho<Icon n="forward" className="size-3" /></span></p>
        <Row light a="Ahmed Raza" b="Aaj" c="PKR 3,700" tag="PAID" />
      </div>
      <Nav on={0} />
    </div>
  );
}

export function InvoiceScreen() {
  return (
    <div className="h-full">
      <Head title="INVOICES" />
      <div className="mx-4 mt-3 rounded-3xl bg-gradient-to-br from-[#1d1d1d] to-accent/50 p-5">
        <p className="font-display text-2xl font-bold leading-none">HAR BILL,<br />HAR BAAR.</p>
        <p className="mt-2 w-fit rounded-full bg-accent px-2 py-0.5 text-[9px] font-bold text-night">PERFECT INVOICE</p>
      </div>
      <p className="mx-4 mt-3 flex items-center gap-2 rounded-full bg-[#1d1d1d] px-4 py-2.5 text-[11px] text-white/40"><Icon n="search" className="size-4" />Invoice talash karein</p>
      <div className="mt-3 flex gap-1.5 px-4 text-[10px] font-bold">
        {["Sab", "Paid", "Baaki", "Aaj", "Is Hafte"].map((t, i) => (
          <span key={t} className={`whitespace-nowrap rounded-full px-2.5 py-1.5 ${i ? "bg-white text-night" : "bg-accent text-night"}`}>{t}</span>
        ))}
      </div>
      <div className="mt-3 space-y-2 px-4">
        <Row a="Ahmed Raza" b="INV-1012" c="PKR 3,700" tag="PAID" />
        <Row a="Bilal Traders" b="INV-1011" c="PKR 9,600" tag="BAAKI" />
        <Row a="Sana Bibi" b="INV-1010" c="PKR 1,680" tag="PAID" />
      </div>
      <Nav on={1} />
    </div>
  );
}

export function KhataScreen() {
  return (
    <div className="h-full">
      <Head title="KHATA BOOK" />
      <p className="pl-11 text-[10px] text-white/50">Udhaar, suppliers & kharcha</p>
      <div className="mx-4 mt-3 rounded-3xl bg-accent p-5 text-night">
        <p className="text-[10px] font-bold text-night/70">LENA BAAKI HAI</p>
        <p className="font-display text-3xl font-bold">PKR 11,660</p>
      </div>
      <div className="mx-4 mt-3 grid grid-cols-3 rounded-full bg-[#1d1d1d] p-1 text-center text-[10px] font-bold">
        <span className="rounded-full bg-white py-2 text-night">UDHAAR</span><span className="py-2">SUPPLIERS</span><span className="py-2">KHARCHA</span>
      </div>
      <div className="mt-3 space-y-2 px-4">
        <Row a="Kamran Sheikh" b="4 din se" c="PKR 4,200" />
        <Row warn a="Ahmed Raza" b="21 din se" c="PKR 6,500" />
        <Row a="Hira Fatima" b="12 din se" c="PKR 960" />
      </div>
      <p className="mx-4 mt-3 flex items-center justify-center gap-1.5 rounded-xl bg-accent py-3 text-xs font-bold text-night"><Icon n="add" className="size-4" />Naya Udhaar</p>
      <Nav on={2} />
    </div>
  );
}

export function StockScreen() {
  const item = (name: string, cat: string, qty: string, low = false) => (
    <div key={name} className="flex items-center gap-3 rounded-2xl bg-white p-3">
      <span className={`grid size-9 place-items-center rounded-xl ${low ? "bg-red-50 text-red-500" : "bg-tint text-[#c26d00]"}`}><Icon n="box" className="size-[18px]" /></span>
      <span className="flex-1"><span className="block text-xs font-semibold">{name}</span><span className="block text-[10px] text-night/50">{cat}</span></span>
      <span className={`text-xs font-bold ${low ? "text-red-500" : ""}`}>{qty}</span>
    </div>
  );
  return (
    <div className="h-full bg-[#f8f8f8] text-night">
      <div className="bg-[#0f0f0f] pb-4 text-white">
        <Head title="STOCK" />
        <p className="mx-4 mt-3 flex items-center gap-2 rounded-full bg-[#1d1d1d] px-4 py-2.5 text-[11px] text-white/40"><Icon n="search" className="size-4" /><span className="flex-1">Item talash karein</span><Icon n="tune" className="size-4 text-white" /></p>
      </div>
      <p className="mx-4 mt-3 flex items-center gap-2 rounded-xl bg-red-100 px-3 py-2 text-[11px] font-semibold text-red-700"><Icon n="warn" className="size-4" />Low Stock Alert</p>
      <p className="px-4 pt-3 text-[9px] font-bold tracking-widest text-night/50">INVENTORY STATUS</p>
      <p className="px-4 font-display font-bold">Live Warehouse</p>
      <div className="mt-2 space-y-2 px-4">
        {item("Basmati Rice 5kg", "Grocery", "9")}
        {item("Cooking Oil 5L", "Grocery", "24")}
        {item("Cheeni 1kg", "KAM STOCK", "3", true)}
        {item("Sabun", "OUT OF STOCK", "0", true)}
      </div>
    </div>
  );
}

export function AnalyticsScreen() {
  return (
    <div className="h-full">
      <Head title="ANALYTICS" />
      <div className="mx-4 mt-3 grid grid-cols-3 rounded-full bg-[#1d1d1d] p-1 text-center text-[10px] font-bold">
        <span className="py-2">AAJ</span><span className="rounded-full bg-accent py-2 text-night">IS HAFTE</span><span className="py-2">IS MAHINE</span>
      </div>
      <p className="px-5 pt-4 text-[10px] font-bold tracking-widest text-white/50">TOTAL SALES REVENUE</p>
      <p className="flex items-center gap-2 px-5 font-display text-4xl font-bold">PKR 48,920<Icon n="trend" className="size-6 text-accent" /></p>
      <div className="mx-4 mt-4 flex h-48 items-end gap-2 rounded-3xl bg-[#1d1d1d] p-4">
        {[40, 62, 35, 78, 55, 100, 70].map((h, i) => (
          <span key={i} style={{ height: `${h}%` }} className={`flex-1 rounded-lg ${h === 100 ? "bg-accent" : "bg-white/15"}`} />
        ))}
      </div>
      <p className="px-5 pt-3 text-xs font-bold">Top Selling Items</p>
      <div className="mt-2 space-y-2 px-4">
        <Row a="Cooking Oil 5L" b="24 units" c="PKR 76,800" />
        <Row a="Basmati Rice 5kg" b="9 units" c="PKR 16,650" />
      </div>
    </div>
  );
}

export function AssistantScreen() {
  return (
    <div className="h-full">
      <Head title="AI ASSISTANT" />
      <p className="pl-11 text-[10px] text-white/40">Demo jawab, farzi data se</p>
      <div className="mt-4 space-y-3 px-4 text-xs leading-snug">
        <p className="mr-10 flex gap-2 rounded-3xl rounded-tl-md bg-[#1d1d1d] p-4"><Icon n="spark" className="size-4 text-accent" />Assalam-u-Alaikum! Apni dukaan ke baare mein poochhein.</p>
        <p className="ml-14 rounded-3xl rounded-tr-md bg-accent p-4 text-night">Kitna udhaar abhi baaki hai?</p>
        <p className="mr-10 rounded-3xl rounded-tl-md bg-[#1d1d1d] p-4">Khata mein PKR 11,660 lena baaki hai. Sab se purana: Ahmed Raza, 21 din.</p>
      </div>
      <p className="absolute inset-x-4 bottom-5 flex items-center gap-2 rounded-full bg-[#1d1d1d] py-2 pl-4 pr-2 text-[11px] text-white/40"><span className="flex-1">Message likhein</span><Icon n="mic" className="size-4" /><span className="rounded-full bg-accent p-2 text-night"><Icon n="send" className="size-4" /></span></p>
    </div>
  );
}
