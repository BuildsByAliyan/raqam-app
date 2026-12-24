export default function TextPage({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <article className="mx-auto max-w-2xl px-5 py-16 leading-relaxed [&_h2]:mb-2 [&_h2]:mt-10 [&_h2]:text-2xl [&_h2]:font-semibold [&_p]:text-white/70">
      <h1 className="mb-6 text-4xl font-bold tracking-tight">{title}</h1>
      {children}
    </article>
  );
}
