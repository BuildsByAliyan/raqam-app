import Intro from "@/components/intro/Intro";
import Hero from "@/components/hero/Hero";
import Marquee from "@/components/sections/Marquee";
import Showcase from "@/components/sections/Showcase";
import Bento from "@/components/sections/Bento";
import Download from "@/components/sections/Download";
import Faq from "@/components/sections/Faq";
import ContactCTA from "@/components/sections/ContactCTA";
import { isApkReady } from "@/lib/release";

export default async function Home() {
  const apkReady = await isApkReady();

  return (
    <>
      <Intro />
      <Hero apkReady={apkReady} />
      <Marquee />
      <Showcase />
      <Bento />
      <Download apkReady={apkReady} />
      <Faq />
      <ContactCTA />
    </>
  );
}
