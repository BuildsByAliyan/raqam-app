import type { Metadata } from "next";
import TextPage from "@/components/ui/TextPage";

export const metadata: Metadata = { title: "Terms" };

export default function Terms() {
  return (
    <TextPage title="Istemal ki sharaait">
      <p>Aakhri tabdeeli: 23 December 2026</p>
      <h2>Demo hai, asli product nahi</h2>
      <p>RAQAM ka demo sirf dikhane ke liye hai. Is mein apna asli hisaab na rakhein, data kisi bhi waqt mit sakta hai.</p>
      <h2>Zimmedari</h2>
      <p>Demo jaisa hai waisa diya gaya hai, bina kisi guarantee ke.</p>
      <h2>Custom app</h2>
      <p>Kisi client ke liye app ki qeemat, features aur waqt alag se likh kar tay honge.</p>
    </TextPage>
  );
}
