import Link from "next/link";
import TextPage from "@/components/ui/TextPage";

export default function NotFound() {
  return (
    <TextPage title="Yeh page nahi mila">
      <p>Link ghalat hai ya page hata diya gaya hai.</p>
      <Link href="/" className="mt-8 inline-block rounded-full bg-accent px-7 py-3.5 font-semibold text-night">Home par jayein</Link>
    </TextPage>
  );
}
