import { openai } from '@ai-sdk/openai'
import { generateText } from 'ai'
import dotenv from 'dotenv'

dotenv.config()

async function testAIGateway() {
  try {
    console.log('Testing Vercel AI Gateway...')
    console.log('API Key loaded:', process.env.VERCEL_AI_GATEWAY_API_KEY ? '✅' : '❌')
    
    const { text } = await generateText({
      model: openai('gpt-4o-mini', {
        apiKey: process.env.VERCEL_AI_GATEWAY_API_KEY,
      }),
      prompt: 'Say hello in one sentence.',
    })
    
    console.log('✅ AI Gateway working!')
    console.log('Response:', text)
    
  } catch (error) {
    console.error('❌ Error:', error.message)
    if (error.status) {
      console.error('Status:', error.status)
    }
  }
}

testAIGateway()
