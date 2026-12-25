export default function Phone({ children, className = "" }: { children: React.ReactNode; className?: string }) {
  return (
    <div className={`w-[290px] shrink-0 rounded-[3rem] border border-white/20 bg-black p-2.5 shadow-[0_50px_100px_-20px_rgb(0_0_0/.8)] ${className}`}>
      <div className="relative h-[590px] overflow-hidden rounded-[2.4rem] bg-[#0f0f0f]">
        <div className="absolute left-1/2 top-2.5 z-10 h-6 w-24 -translate-x-1/2 rounded-full bg-black" />
        {children}
      </div>
    </div>
  );
}
