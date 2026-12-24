export function LogoMark({ className = "" }: { className?: string }) {
  return (
    <svg viewBox="0 0 300 300" fill="currentColor" className={className} aria-hidden="true">
      <path d="M0 0H200A100 100 0 0 1 300 100A100 100 0 0 1 200 200V100H0Z" />
      <path d="M0 200A100 100 0 0 1 100 100V300H0Z" />
      <path d="M100 200H300V300H200A100 100 0 0 1 100 200Z" />
    </svg>
  );
}

export function Logo() {
  return (
    <span className="flex items-center gap-2.5">
      <LogoMark className="size-7 text-purple" />
      <span className="font-display text-xl font-bold">RAQAM</span>
    </span>
  );
}
