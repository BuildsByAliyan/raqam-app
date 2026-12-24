import Hero from "@/components/hero/Hero";
import Screens from "@/components/sections/Screens";
import HowItWorks from "@/components/sections/HowItWorks";
import Download from "@/components/sections/Download";
import { isApkReady } from "@/lib/release";
import ContactCTA from "@/components/sections/ContactCTA";

export default async function Home() {
  const apkReady = await isApkReady();

  return (
    <>
      <Hero apkReady={apkReady} />
      <Download apkReady={apkReady} />
      <Screens />
      <HowItWorks />
      <ContactCTA />
    </>
  );
}
