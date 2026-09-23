import dotenv from 'dotenv'
import { generateText } from 'ai'
import { createOpenAI } from '@ai-sdk/openai'

dotenv.config()

const client = createOpenAI({
  apiKey: process.env.VERCEL_AI_GATEWAY_API_KEY,
  baseURL: 'https://ai-gateway.vercel.sh/v1'
})

async function testModel(modelName) {
  try {
    console.log(`\n🧪 Testing ${modelName}...`)
    
    const result = await generateText({
      model: client(modelName),
      prompt: 'Say hello in one sentence',
      maxTokens: 50
    })

    console.log(`✅ ${modelName} WORKS!`)
    console.log(`Response: ${result.text}`)
    return true
  } catch (error) {
    console.log(`❌ ${modelName} FAILED: ${error.message}`)
    return false
  }
}

async function test() {
  const freeModels = [
    'openai/gpt-4o-mini',
    'anthropic/claude-3-5-haiku-20241022',
    'google/gemini-1.5-flash'
  ]

  console.log('🔍 Testing FREE models with Vercel AI Gateway...\n')
  
  for (const model of freeModels) {
    await testModel(model)
  }
}

test()
