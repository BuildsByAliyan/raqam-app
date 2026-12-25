<a href="https://github.com/BuildsByAliyan/raqam-app/releases/latest"><img src="brand/readme/hero.svg" width="100%" alt="RAQAM: dukaan ka har hisaab, ek hi app mein"></a>

<p align="center">
  <a href="https://github.com/BuildsByAliyan/raqam-app/releases/latest/download/raqam-demo.apk"><img src="https://img.shields.io/badge/Download-Android%20APK-F7931E?style=for-the-badge&logo=android&logoColor=white" alt="APK download"></a>
  <img src="https://img.shields.io/badge/Flutter-0C1010?style=for-the-badge&logo=flutter&logoColor=FFB04D" alt="Flutter">
  <img src="https://img.shields.io/badge/Next.js-0C1010?style=for-the-badge&logo=nextdotjs&logoColor=white" alt="Next.js">
</p>

**RAQAM** dukaandaar ke liye bill, udhaar khata, stock aur sales report ki app hai. Yeh **showcase demo** hai: data farzi hai aur sirf aapke phone mein rehta hai.

<img src="brand/readme/screens.svg" width="100%" alt="App ki screens">

## Kya kya hai

<img src="brand/readme/features.svg" width="100%" alt="Features">

| Hissa | Kya kar sakte hain |
|---|---|
| Invoice | Bill banana, discount/tax, PDF, WhatsApp share |
| Khata | Udhaar, supplier, kharcha |
| Stock | Item add/edit, kam stock alert, barcode |
| Reports | Sales analytics aur PDF report |
| Account | Profile, dukaan ki details, password, security settings |
| AI assistant | Demo jawab, farzi data se (asli AI nahi) |

## Kaise chalta hai

<img src="brand/readme/workflow.svg" width="100%" alt="Website se rabta tak ke 4 qadam">

## Demo login

<img src="brand/readme/download.svg" width="100%" alt="Demo login">

| Email | Password | SMS code | Reset code |
|---|---|---|---|
| `demo@raqam.test` | `raqam123` | `123456` | `1234` |

## Project

| Folder | Kya hai |
|---|---|
| `app/` | Flutter demo app |
| `website/` | Next.js website (Vercel, Root Directory = `website`) |
| `brand/` | Logo, social images, README animations |
| `docs/` | Design system aur roadmap |

```bash
cd website && npm install && npm run dev
```

APK GitHub Actions khud banata hai (`.github/workflows/app.yml`). Website ke links aur WhatsApp number: `website/src/config/site.ts`.

## Apni dukaan ki app chahiye?

[GitHub par message likhein](https://github.com/BuildsByAliyan/raqam-app/issues/new)
