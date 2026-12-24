// Release mein APK maujood ho tabhi install button dikhayein.
export async function isApkReady(): Promise<boolean> {
  try {
    const res = await fetch("https://api.github.com/repos/BuildsByAliyan/raqam-app/releases/latest", {
      next: { revalidate: 300 },
    });
    if (!res.ok) return false;
    const data: { assets?: { name: string }[] } = await res.json();
    return data.assets?.some((a) => a.name === "raqam-demo.apk") ?? false;
  } catch {
    return false;
  }
}
