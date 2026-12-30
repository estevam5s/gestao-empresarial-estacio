'use client'
import { useState } from 'react'
import { Moon, Sun } from 'lucide-react'
import { useTema } from '@/components/painel/casca'
import { Campo, Certeza, Lendo, Marca, Topo, useDados, useGravar } from '@/components/ui'
import { servidor, useEu } from '@/lib/sessao'
import { enviarFoto, supabase, tirarFoto } from '@/lib/supabase'
import { diaHora } from '@/lib/formato'
import { ACOES, detalhe, ONDE, tomAcao } from '@/lib/historico'
import { nomePapel, PAPEIS } from '@/lib/papeis'

const caixa = 'rounded-[26px] border border-linha bg-cd p-5 sm:p-6'
export default function Perfil() {
  const { eu, mudar } = useEu(), { tema, trocar } = useTema(), dados = useGravar(), senha = useGravar()
  const [nome, setNome] = useState(eu.name), [s, setS] = useState({ atual: '', nova: '', outra: '' })
  const meus = useDados(async () => { const { data, error } = await supabase.from('logs').select('id, action, resource, details, created_at').eq('user_id', eu.id).order('created_at', { ascending: false }).limit(12); if (error) throw error; return data as any[] }, [eu.id])
  const gravar = async (d: any, ok: string) => { if (await dados.gravar(() => supabase.from('admin_users').update(d).eq('id', eu.id).select('id').single(), ok)) { mudar(d); return true } return false }
  async function foto(a?: File) {
    if (!a) return
    await dados.gravar(async () => {
      const img = await createImageBitmap(a).catch(() => { throw new Error('Não consegui abrir esta imagem.') })
      const lado = Math.min(img.width, img.height), tela = Object.assign(document.createElement('canvas'), { width: 320, height: 320 })
      tela.getContext('2d')!.drawImage(img, (img.width - lado) / 2, (img.height - lado) / 2, lado, lado, 0, 0, 320, 320)
      const blob = await new Promise<Blob | null>((r) => tela.toBlob(r, 'image/jpeg', 0.85)), antiga = eu.avatar_url
      if (!blob) throw new Error('Não consegui preparar a foto.')
      const avatar_url = await enviarFoto(`${eu.id}-${Date.now()}.jpg`, blob), r = await supabase.from('admin_users').update({ avatar_url }).eq('id', eu.id).select('id').single()
      if (r.error) throw r.error
      mudar({ avatar_url }); if (antiga) tirarFoto(antiga)
    }, 'Foto trocada.')
  }
  const trocarSenha = () => senha.gravar(async () => {
    if (s.nova.length < 10) throw new Error('Use pelo menos 10 caracteres.')
    if (s.nova !== s.outra) throw new Error('As duas senhas novas estão diferentes.')
    await servidor('senha', 'POST', { atual: s.atual, nova: s.nova }); setS({ atual: '', nova: '', outra: '' })
  }, 'Senha trocada. As outras sessões foram encerradas.')
  return <>
    <Topo titulo="Perfil" texto={`${eu.email}, ${nomePapel(eu.role)}`} />
    <div className="bento grid items-start gap-3 lg:grid-cols-2 2xl:grid-cols-3">
      <form className={`${caixa} grid gap-5`} onSubmit={(e) => { e.preventDefault(); gravar({ name: nome.trim() }, 'Nome salvo.') }}><h2 className="text-[17px] font-semibold">Seus dados</h2><div className="flex items-center gap-4"><span className="grid size-20 shrink-0 place-items-center overflow-hidden rounded-full bg-[var(--btn)] text-[30px] font-semibold text-[var(--btn-t)]">{eu.avatar_url ? <img src={eu.avatar_url} alt="Sua foto" className="size-full object-cover" /> : (eu.name || '?')[0]}</span><div><label className="bt cursor-pointer focus-within:outline focus-within:outline-2">{dados.ocupado ? 'Enviando' : 'Trocar foto'}<input type="file" accept="image/png,image/jpeg,image/webp" className="sr-only" disabled={dados.ocupado} onChange={(e) => { foto(e.target.files?.[0]); e.target.value = '' }} /></label><p className="mt-2 text-[12.5px] text-tinta3">PNG, JPG ou WebP. Ela é reduzida antes de enviar.</p></div></div><Campo rotulo="Nome"><input required maxLength={80} value={nome} onChange={(e) => setNome(e.target.value)} /></Campo><button className="bt cheio justify-self-start" disabled={dados.ocupado || !nome.trim() || nome.trim() === eu.name}>Salvar</button></form>
      <form className={`${caixa} grid gap-4`} onSubmit={(e) => { e.preventDefault(); trocarSenha() }}><div><h2 className="text-[17px] font-semibold">Trocar a senha</h2><p className="mt-1 text-[13px] text-tinta2">Dez caracteres ou mais. Uma frase curta funciona bem.</p></div><input type="text" name="usuario" autoComplete="username" value={eu.email} readOnly hidden /><Campo rotulo="Senha atual"><input type="password" autoComplete="current-password" required value={s.atual} onChange={(e) => setS({ ...s, atual: e.target.value })} /></Campo><div className="fl"><Campo rotulo="Senha nova"><input type="password" autoComplete="new-password" minLength={10} required value={s.nova} onChange={(e) => setS({ ...s, nova: e.target.value })} /></Campo><Campo rotulo="Repita a nova"><input type="password" autoComplete="new-password" required value={s.outra} onChange={(e) => setS({ ...s, outra: e.target.value })} /></Campo></div>{senha.erro && <p className="erro" role="alert">{senha.erro}</p>}<button className="bt cheio justify-self-start" disabled={senha.ocupado}>Trocar senha</button></form>
      <section className={`${caixa} grid gap-4`}><h2 className="text-[17px] font-semibold">Neste aparelho</h2><button type="button" className="bt justify-self-start" onClick={trocar}>{tema === 'dark' ? <Sun size={16} /> : <Moon size={16} />}{tema === 'dark' ? 'Usar o tema claro' : 'Usar o tema escuro'}</button><div className="border-t border-linha pt-4"><p className="mb-3 text-[13.5px] text-tinta2">Entrou em outro computador ou celular e esqueceu aberto? Encerre as outras sessões daqui.</p><Certeza className="justify-self-start" rotulo="Encerrar outras sessões" pergunta="Confirmar: encerrar" disabled={dados.ocupado} aoConfirmar={() => dados.gravar(() => servidor('sessoes', 'POST', {}), 'As outras sessões foram encerradas.')} /></div><div className="border-t border-linha pt-4"><h3 className="text-[14px] font-medium">Seu papel: {nomePapel(eu.role)}</h3><p className="mt-1 text-[13.5px] text-tinta2">{PAPEIS.find((p) => p.id === eu.role)?.texto}</p></div></section>
      <section className={`${caixa} lg:col-span-2 2xl:col-span-3`}><h2 className="mb-3 text-[17px] font-semibold">O que você fez por último</h2>{!meus.d ? meus.erro ? <p className="erro">{meus.erro}</p> : <Lendo linhas={3} /> : meus.d.length ? <ul className="grid gap-x-8 lg:grid-cols-2">{meus.d.map((x) => <li key={x.id} className="flex items-center gap-3 border-t border-linha py-2.5 text-[13.5px]"><Marca tom={tomAcao(x.action)}>{ACOES[x.action] || x.action}</Marca><span className="min-w-0 flex-1 truncate">{ONDE[x.resource] || x.resource}{detalhe(x) ? `: ${detalhe(x)}` : ''}</span><small className="shrink-0 text-tinta3">{diaHora(x.created_at)}</small></li>)}</ul> : <p className="text-[13.5px] text-tinta2">Nada ainda.</p>}</section>
    </div>
  </>
}
