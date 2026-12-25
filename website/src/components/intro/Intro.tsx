// Logo jud kar banta hai, phir logo ke andar se poori website khulti hai.
const pieces = [
  "M0 0H200A100 100 0 0 1 300 100A100 100 0 0 1 200 200V100H0Z",
  "M0 200A100 100 0 0 1 100 100V300H0Z",
  "M100 200H300V300H200A100 100 0 0 1 100 200Z",
];

// Ek tab mein intro sirf pehli dafa.
const once = `try{if(sessionStorage.getItem("intro"))document.documentElement.classList.add("intro-seen");else sessionStorage.setItem("intro","1")}catch(e){}`;

export default function Intro() {
  return (
    <>
      <script dangerouslySetInnerHTML={{ __html: once }} />
      <div className="intro" aria-hidden="true">
        <svg viewBox="0 0 300 300" preserveAspectRatio="xMidYMid meet" overflow="visible">
          <defs>
            <mask id="cut" maskUnits="userSpaceOnUse" x="-3000" y="-3000" width="6300" height="6300">
              <rect x="-3000" y="-3000" width="6300" height="6300" fill="#fff" />
              <g transform="translate(90 90) scale(.4)">
                <g className="intro-hole" fill="#000">{pieces.map((d) => <path key={d} d={d} />)}</g>
              </g>
            </mask>
          </defs>
          <rect x="-3000" y="-3000" width="6300" height="6300" fill="#7c3aed" mask="url(#cut)" />
          <g transform="translate(90 90) scale(.4)" fill="#fff">
            {pieces.map((d) => <path key={d} d={d} className="intro-piece" />)}
          </g>
        </svg>
      </div>
    </>
  );
}
