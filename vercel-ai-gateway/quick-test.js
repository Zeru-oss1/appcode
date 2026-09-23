import dotenv from 'dotenv'
import { generateText } from 'ai'
import { createOpenAI } from '@ai-sdk/openai'

dotenv.config()

console.log('🔑 API Key loaded:', process.env.VERCEL_AI_GATEWAY_API_KEY ? '✅' : '❌')

const openai = createOpenAI({
  apiKey: process.env.VERCEL_AI_GATEWAY_API_KEY,
  baseURL: 'https://api.vercel.com/v1'
})

async function test() {
  try {
    console.log('🚀 Testing AI Gateway...')
    
    const result = await generateText({
      model: openai('anthropic/claude-opus-5'),
      prompt: 'Say hello!'
    })

    console.log('✅ Success!')
    console.log('Response:', result.text)
  } catch (error) {
    console.log('❌ Error:', error.message)
    if (error.cause) {
      console.log('Cause:', error.cause)
    }
  }
}

test()
