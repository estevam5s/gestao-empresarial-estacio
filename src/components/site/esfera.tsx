'use client'
import { useEffect, useRef } from 'react'
const FRAG = `precision highp float;uniform vec2 r;uniform float t;uniform vec2 m;
void main(){vec2 p=(gl_FragCoord.xy*2.-r)/r.y;float d=dot(p,p);if(d>1.){gl_FragColor=vec4(0.);return;}
vec3 n=vec3(p,sqrt(1.-d));float a=.42+m.x*.35;float c=cos(a),s=sin(a);vec3 q=vec3(n.x*c-n.y*s,n.x*s+n.y*c,n.z);
float o=q.y*15.+sin(q.x*2.6+t*.55)*1.5+sin(q.z*3.+t*.32)*.9+m.y*1.6;float f=fract(o);float al=smoothstep(0.,.2,f)*(1.-smoothstep(.55,1.,f));
float g=dot(n,normalize(vec3(-.45+m.x*.5,.7+m.y*.5,.75)));float h=.5+.5*sin(q.x*1.7-q.y*1.1+t*.22);
vec3 x=mix(vec3(.02,.30,.20),vec3(.81,.95,.17),smoothstep(.05,.95,h));x=mix(x,vec3(.13,.62,.66),smoothstep(.35,1.,.5-q.y*.8)*.8);x=mix(x,vec3(.98,.52,.05),smoothstep(.55,1.,q.x*.7-q.y*.75)*.75);
vec3 k=x*(.13+.95*al*max(g,.06))+vec3(1.)*pow(max(g,0.),22.)*al*.65;k+=x*pow(1.-n.z,3.)*.55;float b=smoothstep(1.,.975,d);gl_FragColor=vec4(k*b,b);}`
/** Esfera de prateleiras curvas, desenhada na placa de vídeo. Para quando sai da tela. */
export default function Esfera() {
  const ref = useRef<HTMLCanvasElement>(null)
  useEffect(() => {
    const cv = ref.current!, gl = cv.getContext('webgl', { alpha: true, antialias: false, premultipliedAlpha: true }); if (!gl) return
    const sh = (t: number, s: string) => { const x = gl.createShader(t)!; gl.shaderSource(x, s); gl.compileShader(x); return x }, p = gl.createProgram()!
    gl.attachShader(p, sh(gl.VERTEX_SHADER, 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}')); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, FRAG)); gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) return
    gl.useProgram(p); gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW); gl.enableVertexAttribArray(0); gl.bindAttribLocation(p, 0, 'a'); const a = gl.getAttribLocation(p, 'a'); gl.enableVertexAttribArray(a); gl.vertexAttribPointer(a, 2, gl.FLOAT, false, 0, 0)
    const R = gl.getUniformLocation(p, 'r'), T = gl.getUniformLocation(p, 't'), M = gl.getUniformLocation(p, 'm'), calmo = matchMedia('(prefers-reduced-motion: reduce)').matches; let raf = 0, visivel = true, mx = 0, my = 0, ax = 0, ay = 0
    const tam = () => { const d = Math.min(2, devicePixelRatio || 1), l = Math.round(cv.clientWidth * d); if (cv.width !== l) { cv.width = cv.height = l; gl.viewport(0, 0, l, l) } }
    const des = (t: number) => { tam(); ax += (mx - ax) * 0.05; ay += (my - ay) * 0.05; gl.uniform2f(R, cv.width, cv.height); gl.uniform1f(T, t / 1000); gl.uniform2f(M, ax, ay); gl.drawArrays(gl.TRIANGLES, 0, 3); cv.classList.add('pronta'); raf = visivel && !calmo ? requestAnimationFrame(des) : 0 }
    const o = new IntersectionObserver(([e]) => { visivel = e.isIntersecting; if (visivel && !raf) raf = requestAnimationFrame(des) }); o.observe(cv)
    const mv = (e: PointerEvent) => { mx = e.clientX / innerWidth - 0.5; my = 0.5 - e.clientY / innerHeight }; if (!calmo) addEventListener('pointermove', mv, { passive: true })
    return () => { cancelAnimationFrame(raf); o.disconnect(); removeEventListener('pointermove', mv) }
  }, [])
  return <canvas ref={ref} className="esfera" aria-hidden />
}
