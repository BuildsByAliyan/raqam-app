"use client";

import { useEffect } from "react";
import { usePathname } from "next/navigation";
import Lenis from "lenis";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";

/** Smooth scroll aur scroll animations. Markup mein data-reveal / data-speed lagayein. */
export default function Motion() {
  const path = usePathname();

  useEffect(() => {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    gsap.registerPlugin(ScrollTrigger);

    const lenis = new Lenis({ anchors: { offset: -80 } });
    lenis.on("scroll", ScrollTrigger.update);
    const tick = (t: number) => lenis.raf(t * 1000);
    gsap.ticker.add(tick);
    gsap.ticker.lagSmoothing(0);

    const ctx = gsap.context(() => {
      gsap.utils.toArray<HTMLElement>("[data-reveal]").forEach((el) => {
        gsap.from(el, {
          y: 70, opacity: 0, duration: 1.1, ease: "power4.out",
          delay: Number(el.dataset.reveal) || 0,
          scrollTrigger: { trigger: el, start: "top 90%", once: true },
        });
      });
      gsap.utils.toArray<HTMLElement>("[data-speed]").forEach((el) => {
        gsap.to(el, {
          yPercent: Number(el.dataset.speed), ease: "none",
          scrollTrigger: { trigger: el.closest("section"), start: "top top", end: "bottom top", scrub: true },
        });
      });
      gsap.utils.toArray<HTMLElement>("[data-grow]").forEach((el) => {
        gsap.from(el, {
          scaleY: 0, transformOrigin: "bottom", duration: 1.2, ease: "elastic.out(1,.6)",
          delay: Number(el.dataset.grow) || 0,
          scrollTrigger: { trigger: el.parentElement, start: "top 85%", once: true },
        });
      });
      gsap.to("[data-progress]", {
        scaleX: 1, ease: "none",
        scrollTrigger: { start: 0, end: "max", scrub: true },
      });
    });

    return () => {
      ctx.revert();
      gsap.ticker.remove(tick);
      lenis.destroy();
    };
  }, [path]);

  return <div data-progress className="fixed inset-x-0 top-0 z-50 h-0.5 origin-left scale-x-0 bg-lilac" />;
}
