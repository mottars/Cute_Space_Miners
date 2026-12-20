import base64, math, sys
font = base64.b64encode(open('/tmp/logo/fredoka-latin-700-normal.woff2','rb').read()).decode()
def star(cx,cy,r,rot=-90,inner=0.45):
    pts=[]
    for i in range(10):
        rr = r if i%2==0 else r*inner
        a = math.radians(rot+i*36)
        pts.append(f"{cx+rr*math.cos(a):.1f},{cy+rr*math.sin(a):.1f}")
    return " ".join(pts)
def sparkle(cx,cy,r):
    s=r*0.22
    return f"M{cx},{cy-r} Q{cx+s},{cy-s} {cx+r},{cy} Q{cx+s},{cy+s} {cx},{cy+r} Q{cx-s},{cy+s} {cx-r},{cy} Q{cx-s},{cy-s} {cx},{cy-r}Z"

def logo(bg, icon=False, square=False):
    dy = 285 if square else 0
    W,H=1600,(1600 if square else 1000)
    o=[]
    vb = '460 30 680 680' if icon else f'0 0 {W} {H}'
    sz = 'width="1024" height="1024"' if icon else f'width="{W}" height="{H}"'
    o.append(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}" {sz}>')
    o.append(f'''<defs>
<style>@font-face{{font-family:"Fredoka";font-weight:700;src:url(data:font/woff2;base64,{font}) format("woff2");}}
.t{{font-family:"Fredoka";font-weight:700;text-anchor:middle;paint-order:stroke fill;stroke-linejoin:round;}}</style>
<radialGradient id="space" cx="50%" cy="40%" r="75%"><stop offset="0" stop-color="#5b2a9e"/><stop offset=".55" stop-color="#2a1660"/><stop offset="1" stop-color="#0f0a2e"/></radialGradient>
<radialGradient id="planet" cx="38%" cy="30%" r="80%"><stop offset="0" stop-color="#8fe3ff"/><stop offset=".5" stop-color="#3aa7f0"/><stop offset="1" stop-color="#1d4fb8"/></radialGradient>
<radialGradient id="shade" cx="35%" cy="28%" r="78%"><stop offset=".55" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#14104a" stop-opacity=".45"/></radialGradient>
<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff27a"/><stop offset=".5" stop-color="#ffc21a"/><stop offset="1" stop-color="#ff8a00"/></linearGradient>
<linearGradient id="pink" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffb3e6"/><stop offset="1" stop-color="#ff4fa8"/></linearGradient>
<linearGradient id="ring" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#ff7ac8"/><stop offset=".5" stop-color="#ffd36b"/><stop offset="1" stop-color="#ff7ac8"/></linearGradient>
<linearGradient id="visor" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3b2a8a"/><stop offset="1" stop-color="#1a1450"/></linearGradient>
<linearGradient id="gem" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f3b6ff"/><stop offset="1" stop-color="#9b3cf0"/></linearGradient>
<linearGradient id="gem2" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#b8fff0"/><stop offset="1" stop-color="#18c9a8"/></linearGradient>
<clipPath id="pc"><circle cx="800" cy="345" r="165"/></clipPath>
<clipPath id="front"><rect x="0" y="355" width="1600" height="400" transform="rotate(-12 800 355)"/></clipPath>
<filter id="drop" x="-10%" y="-10%" width="120%" height="130%"><feDropShadow dx="0" dy="12" stdDeviation="6" flood-color="#120a3a" flood-opacity=".55"/></filter>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>
</defs>''')
    if bg:
        o.append(f'<rect width="{W}" height="{H}" fill="url(#space)"/>')
        import random; random.seed(7)
        for _ in range(140):
            x,y=random.uniform(0,W),random.uniform(0,H); r=random.choice([1.2,1.6,2.2,3])
            o.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{r}" fill="#fff" opacity="{random.uniform(.4,1):.2f}"/>')
    o.append(f'<g transform="translate(0 {85+dy})">')
    # glow behind planet
    o.append('<circle cx="800" cy="345" r="210" fill="#7fd8ff" opacity=".35" filter="url(#glow)"/>')
    # ring back half
    ring='<ellipse cx="800" cy="355" rx="290" ry="62" fill="none" stroke="url(#ring)" stroke-width="26" transform="rotate(-12 800 355)"/>'
    ringo='<ellipse cx="800" cy="355" rx="290" ry="62" fill="none" stroke="#5a1f7a" stroke-width="38" transform="rotate(-12 800 355)"/>'
    o.append(ringo); o.append(ring)
    # planet
    o.append('<circle cx="800" cy="345" r="171" fill="#1a1450"/>')
    o.append('<g clip-path="url(#pc)"><circle cx="800" cy="345" r="165" fill="url(#planet)"/>'
             '<path d="M660,270 q40,-60 110,-40 q50,20 30,70 q-20,40 -80,30 q-50,-5 -60,-60z" fill="#6ee07a"/>'
             '<path d="M820,380 q60,-30 120,0 q30,40 -10,80 q-50,30 -100,0 q-40,-40 -10,-80z" fill="#6ee07a"/>'
             '<path d="M640,400 q30,-10 50,20 q10,30 -30,35 q-35,0 -20,-55z" fill="#f7d774"/>'
             '<path d="M700,190 q100,-20 200,0 l0,-40 l-200,0z" fill="#ffffff"/>'
             '<circle cx="800" cy="345" r="165" fill="url(#shade)"/>'
             '<ellipse cx="735" cy="265" rx="55" ry="30" fill="#fff" opacity=".45" transform="rotate(-30 735 265)"/></g>')
    # gems on planet
    def gemp(x,y,s,g,rot):
        return (f'<g transform="translate({x} {y}) rotate({rot}) scale({s})">'
                f'<polygon points="0,-60 26,-20 18,22 -18,22 -26,-20" fill="url(#{g})" stroke="#1a1450" stroke-width="7" stroke-linejoin="round"/>'
                f'<polygon points="0,-60 8,-20 0,22 -10,-20" fill="#fff" opacity=".45"/></g>')
    o.append(gemp(640,300,1.0,'gem',-55)); o.append(gemp(628,350,0.7,'gem2',-75))
    o.append(gemp(962,318,0.95,'gem2',58)); o.append(gemp(975,370,0.6,'gem',80))
    # ring front half
    o.append(f'<g clip-path="url(#front)">{ringo}{ring}</g>')
    # astronaut miner on top of planet (feet at ~y182)
    o.append('''<g transform="translate(800 184) scale(1.3) translate(0 -64)" stroke="#1a1450" stroke-width="7" stroke-linejoin="round" stroke-linecap="round">
  <!-- pickaxe -->
  <g transform="rotate(28 70 -10)">
   <rect x="64" y="-70" width="14" height="110" rx="6" fill="#b86b3a"/>
   <path d="M14,-66 Q71,-116 128,-66 Q71,-84 14,-66Z" fill="#cfd8ea"/>
  </g>
  <!-- backpack -->
  <rect x="-62" y="-10" width="30" height="58" rx="12" fill="#ff8fc8"/>
  <!-- legs -->
  <rect x="-30" y="30" width="24" height="34" rx="10" fill="#ffffff"/>
  <rect x="6" y="30" width="24" height="34" rx="10" fill="#ffffff"/>
  <!-- body -->
  <rect x="-42" y="-14" width="84" height="64" rx="28" fill="#ffffff"/>
  <rect x="-18" y="2" width="36" height="22" rx="7" fill="#ffc21a"/>
  <!-- arm holding pickaxe -->
  <ellipse cx="50" cy="8" rx="16" ry="14" fill="#ffffff"/>
  <!-- helmet -->
  <circle cx="0" cy="-62" r="56" fill="#ffffff"/>
  <rect x="-38" y="-88" width="76" height="52" rx="26" fill="url(#visor)"/>
  <circle cx="0" cy="-118" r="9" fill="#ffc21a"/>
  <line x1="0" y1="-109" x2="0" y2="-118" />
 </g>
 <g transform="translate(800 184) scale(1.3) translate(0 -64)">
  <ellipse cx="-14" cy="-62" rx="7" ry="10" fill="#ffffff"/>
  <ellipse cx="14" cy="-62" rx="7" ry="10" fill="#ffffff"/>
  <circle cx="-12" cy="-66" r="3" fill="#1a1450"/><circle cx="16" cy="-66" r="3" fill="#1a1450"/>
  <ellipse cx="-27" cy="-50" rx="7" ry="4" fill="#ff7ac8" opacity=".9"/>
  <ellipse cx="27" cy="-50" rx="7" ry="4" fill="#ff7ac8" opacity=".9"/>
  <path d="M-7,-49 Q0,-42 7,-49" fill="none" stroke="#ffffff" stroke-width="3.5" stroke-linecap="round"/>
  <path d="M-30,-80 Q-24,-86 -14,-86" fill="none" stroke="#ffffff" stroke-width="5" stroke-linecap="round" opacity=".7"/>
 </g>''')
    # stars
    for (x,y,r,rot) in [(430,170,42,-80),(1180,140,34,-100),(1260,330,24,-90),(350,380,26,-95),(1110,470,18,-90)]:
        o.append(f'<polygon points="{star(x,y,r,rot)}" fill="url(#gold)" stroke="#1a1450" stroke-width="6" stroke-linejoin="round"/>')
    for (x,y,r) in [(540,110,18),(1050,90,14),(300,260,12),(1320,220,16),(470,470,12)]:
        o.append(f'<path d="{sparkle(x,y,r)}" fill="#ffffff"/>')
    o.append('</g>')
    if icon:
        o.append('</svg>'); return '\n'.join(o)
    # text
    o.append(f'<g filter="url(#drop)" transform="translate(0 {dy+20 if square else 0})">')
    o.append('<text class="t" x="800" y="670" font-size="130" fill="#fff" stroke="#ffffff" stroke-width="52" letter-spacing="8">CUTE</text>')
    o.append('<text class="t" x="800" y="880" font-size="210" fill="#fff" stroke="#ffffff" stroke-width="60" letter-spacing="4">SPACE MINERS</text>')
    o.append('<text class="t" x="800" y="670" font-size="130" fill="url(#pink)" stroke="#1a1450" stroke-width="30" letter-spacing="8">CUTE</text>')
    o.append('<text class="t" x="800" y="670" font-size="130" fill="none" stroke="#ffffff" stroke-width="10" letter-spacing="8" opacity="0">.</text>')
    o.append('<text class="t" x="800" y="880" font-size="210" fill="url(#gold)" stroke="#1a1450" stroke-width="36" letter-spacing="4">SPACE MINERS</text>')
    o.append('</g>')
    # glossy highlights
    o.append('<text class="t" x="800" y="880" font-size="210" fill="none" stroke="#fff6c0" stroke-width="5" letter-spacing="4" opacity=".0">SPACE MINERS</text>')
    o.append('</svg>')
    return "\n".join(o)
open('/tmp/logo/logo.svg','w').write(logo(False))
open('/tmp/logo/logo-bg.svg','w').write(logo(True))
open('/tmp/logo/logo-square.svg','w').write(logo(False,square=True))
open('/tmp/logo/logo-square-bg.svg','w').write(logo(True,square=True))
open('/tmp/logo/icon.svg','w').write(logo(True,True))
