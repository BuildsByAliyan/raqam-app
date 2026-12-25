import type { Metadata, Viewport } from "next";
import "@fontsource-variable/outfit";
import "@fontsource-variable/figtree";
import "@fontsource/noto-nastaliq-urdu/400.css";
import "./globals.css";
import Header from "@/components/layout/Header";
import Motion from "@/components/fx/Motion";
import Footer from "@/components/layout/Footer";
import { site } from "@/config/site";
import { siteUrl } from "@/config/url";

export const metadata: Metadata = {
  metadataBase: new URL(siteUrl),
  title: { default: `${site.name}: ${site.tagline}`, template: `%s | ${site.name}` },
  description: site.description,
};

export const viewport: Viewport = { themeColor: "#0c1010" };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="ur-Latn" suppressHydrationWarning>
      <body className="flex min-h-screen flex-col antialiased">
        <Motion />
        <Header />
        <main className="flex-1">{children}</main>
        <Footer />
      </body>
    </html>
  );
}
