'use client'
import { useEffect, useState, type FormEvent } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { ArrowLeft, Eye, EyeOff, LoaderCircle } from 'lucide-react'
import Esfera from '@/components/site/esfera'
import { Selo } from '@/components/marca'
import { TELAS } from '@/components/painel/menu'
import { supabase } from '@/lib/supabase'
import { entrar, temSessao } from '@/lib/sessao'

/** Desenho de login.md: cartão à esquerda, painel vivo à direita. */
const campo = 'h-14 w-full rounded-[10px] border border-black/10 bg-white pl-4 text-[15px] font-medium text-black outline-none transition-[border-color,box-shadow] placeholder:text-black/35 focus:border-black/50 focus:shadow-[0_0_0_4px_rgb(206_241_43/.5)] dark:border-white/12 dark:bg-white/[0.04] dark:text-white dark:placeholder:text-white/35 dark:focus:border-white/45'
/** Só volta para uma tela daqui, nunca para outro site. */
async function destino() {
  const v = new URLSearchParams(location.search).get('volta') || ''; if (/^\/[a-z]/.test(v)) return v
  const { data } = await supabase.from('app_settings').select('settings').eq('section', 'painel').maybeSingle(), i = data?.settings?.inicio
  return TELAS.some((t) => t.href === i) ? i : '/dashboard'
}

export default function Login() {
  const router = useRouter(), [ver, setVer] = useState(false), [indo, setIndo] = useState(false), [aviso, setAviso] = useState('')
  useEffect(() => { temSessao().then((s) => { if (s) destino().then((d) => router.replace(d)) }).catch(() => {}) }, [router])
  async function enviar(e: FormEvent<HTMLFormElement>) {
    e.preventDefault(); if (indo) return
    const f = new FormData(e.currentTarget), email = String(f.get('email') || ''), senha = String(f.get('senha') || '')
    if (!email.trim() || !senha) return setAviso('Preencha o e-mail e a senha.')
    setIndo(true); setAviso('')
    const erro = await entrar(email, senha).catch(() => 'Sem conexão com o servidor. Tente de novo.')
    if (erro) { setAviso(erro); setIndo(false) } else router.replace(await destino().catch(() => '/dashboard'))
  }
  return (
    <main className="min-h-[100dvh] bg-white text-black dark:bg-[#05080c] dark:text-white">
      <div className="grid min-h-[100dvh] gap-3 p-3 lg:grid-cols-[0.94fr_1.06fr]">
        <div className="flex flex-col px-2 py-4 sm:px-8 lg:px-10">
          <Link href="/" className="inline-flex w-fit items-center gap-2 rounded-full border border-black/10 px-4 py-2 text-[13px] font-medium text-black/65 transition-colors hover:border-black/30 hover:text-black dark:border-white/12 dark:text-white/65 dark:hover:border-white/35 dark:hover:text-white"><ArrowLeft size={14} aria-hidden /> Voltar ao site</Link>
          <div className="tk-gira mx-auto my-auto w-full max-w-[470px] rounded-[18px] border border-black/10 p-6 sm:p-9 dark:border-white/12">
            <Selo size={48} fundo="#0b1002" cor="#f4f7f2" caixa="#cef12b" />
            <h1 className="mt-7 text-[34px] font-medium leading-[1.05] tracking-[-0.045em] sm:text-[40px]">Entrar no estoque</h1>
            <p className="mt-3 text-[15px] leading-relaxed text-black/60 dark:text-white/60">Use o e-mail e a senha que o administrador do restaurante criou para você.</p>
            <form onSubmit={enviar} noValidate className="mt-8 grid gap-3">
              <label className="relative block"><span className="pointer-events-none absolute right-4 top-1/2 -translate-y-1/2 text-[13px] text-black/50 dark:text-white/50">E-mail</span><input name="email" type="email" autoComplete="username" autoFocus placeholder="voce@exemplo.com" className={`${campo} pr-20`} /></label>
              <div className="relative"><input name="senha" type={ver ? 'text' : 'password'} autoComplete="current-password" aria-label="Senha" placeholder="Sua senha" className={`${campo} pr-28`} /><span className="absolute right-3 top-1/2 flex -translate-y-1/2 items-center gap-1 text-[13px] text-black/50 dark:text-white/50"><button type="button" onClick={() => setVer((v) => !v)} aria-label={ver ? 'Esconder a senha' : 'Mostrar a senha'} className="grid size-8 place-items-center rounded-full hover:bg-black/5 dark:hover:bg-white/10">{ver ? <EyeOff size={16} /> : <Eye size={16} />}</button>Senha</span></div>
              <p role="alert" className="min-h-5 text-[13.5px] font-medium text-[#b3261e] dark:text-[#ff9b92]">{aviso}</p>
              <button disabled={indo} className="flex h-12 items-center justify-center gap-2 rounded-[10px] bg-black text-[15px] font-medium text-white transition-[background-color,transform] hover:bg-black/85 active:scale-[.99] disabled:opacity-60 dark:bg-[#cef12b] dark:text-black dark:hover:bg-[#dcf85a]">{indo && <LoaderCircle size={16} className="animate-spin" aria-hidden />}{indo ? 'Entrando' : 'Entrar'}</button>
            </form>
            <details className="mt-5 text-[13.5px]"><summary className="cursor-pointer font-medium">Esqueci a senha</summary><p className="mt-2 leading-relaxed text-black/60 dark:text-white/60">Peça ao administrador uma senha nova em Usuários. Depois troque por uma sua, no Perfil.</p></details>
            <p className="mt-5 text-[12.5px] leading-relaxed text-black/60 dark:text-white/60">Ao entrar, você concorda com os <Link href="/legal/termos" className="font-medium underline underline-offset-2">Termos</Link> e a <Link href="/legal/privacidade" className="font-medium underline underline-offset-2">Privacidade</Link>.</p>
          </div>
        </div>
        <div className="relative hidden min-h-[560px] overflow-hidden rounded-[18px] bg-[#05080c] p-12 text-white lg:flex">
          <div className="absolute -bottom-[22%] -right-[14%] aspect-square w-[92%] [&>canvas]:size-full"><Esfera /></div>
          <div className="relative z-10 w-full"><h2 className="max-w-[620px] pt-14 text-[60px] font-medium leading-[0.98] tracking-[-0.05em] xl:text-[72px]">O que falta,<br />antes de faltar.</h2><p className="mt-7 max-w-[380px] text-[17px] leading-relaxed text-white/85">A lista de compras sai do que há na prateleira e do que saiu no mês.</p></div>
        </div>
      </div>
    </main>
  )
}
