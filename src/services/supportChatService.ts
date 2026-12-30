import { supabase } from '@/config/supabase'

export interface SupportConversation {
  id: string
  subject: string
  created_at: string
  status: 'open' | 'closed'
  last_message?: string
  last_message_at?: string
  participant_names?: string[]
}

export interface SupportMessage {
  id: string
  conversation_id: string
  sender_id: string
  sender_role: 'admin' | 'support'
  content: string
  created_at: string
}

export const supportChatService = {
  async createConversation(subject: string, adminId: string, supportId: string) {
    const { data, error } = await supabase.from('support_conversations').insert({ subject, status: 'open' }).select('id').single()
    if (error) throw error

    const convId = data.id

    const { error: participantsError } = await supabase.from('support_participants').insert([
      { conversation_id: convId, user_id: adminId, role: 'admin' },
      { conversation_id: convId, user_id: supportId, role: 'support' }
    ])

    if (participantsError) throw participantsError

    return convId as string
  },

  async listConversations(userId: string) {
    const { data, error } = await supabase
      .from('support_conversations')
      .select(`
        id, subject, status, created_at,
        support_participants!inner(user_id),
        support_messages(content, created_at)
      `)
      .order('created_at', { ascending: false })
    if (error) throw error

    // Filter by participant and add last message info
    return (data || []).filter((row: any) =>
      row.support_participants.some((p: any) => p.user_id === userId)
    ).map((r: any) => {
      const lastMessage = r.support_messages?.[r.support_messages.length - 1]
      return {
        id: r.id,
        subject: r.subject,
        status: r.status,
        created_at: r.created_at,
        last_message: lastMessage?.content?.substring(0, 50) + (lastMessage?.content?.length > 50 ? '...' : ''),
        last_message_at: lastMessage?.created_at
      }
    })
  },

  async getMessages(conversationId: string) {
    const { data, error } = await supabase
      .from('support_messages')
      .select('*')
      .eq('conversation_id', conversationId)
      .order('created_at', { ascending: true })
    if (error) throw error
    return (data || []) as SupportMessage[]
  },

  async sendMessage(conversationId: string, senderId: string, senderRole: 'admin' | 'support', content: string) {
    const { data, error } = await supabase.from('support_messages').insert({
      conversation_id: conversationId,
      sender_id: senderId,
      sender_role: senderRole,
      content
    }).select('*').single()

    if (error) throw error

    return data as SupportMessage
  },

  async closeConversation(conversationId: string) {
    const { error } = await supabase
      .from('support_conversations')
      .update({ status: 'closed' })
      .eq('id', conversationId)
    if (error) throw error
    return true
  },

  async deleteConversation(conversationId: string) {
    const { error } = await supabase
      .from('support_conversations')
      .delete()
      .eq('id', conversationId)
    if (error) throw error
    return true
  },

  onMessages(conversationId: string, cb: (msg: SupportMessage) => void) {
    // Confere mensagens novas a cada 4 segundos
    let desde = new Date().toISOString()
    let parado = false
    const relogio = setInterval(async () => {
      const { data } = await supabase.from('support_messages').select('*').eq('conversation_id', conversationId).gt('created_at', desde).order('created_at', { ascending: true })
      for (const m of (data || []) as SupportMessage[]) {
        desde = m.created_at
        if (!parado) cb(m)
      }
    }, 4000)
    return () => {
      parado = true
      clearInterval(relogio)
    }
  }
}
