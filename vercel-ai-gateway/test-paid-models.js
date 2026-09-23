import dotenv from 'dotenv'
import { generateText } from 'ai'
import { createOpenAI } from '@ai-sdk/openai'

dotenv.config()

const client = createOpenAI({
  apiKey: process.env.VERCEL_AI_GATEWAY_API_KEY,
  baseURL: 'https://api.vercel.com/v1'
})

async function testPaidModel(modelName) {
  try {
    console.log(`\n🧪 Testing ${modelName}...`)
    
    const result = await generateText({
      model: client(modelName),
      prompt: 'Hello! Say hi back in one word',
      maxTokens: 10
    })

    console.log(`✅ ${modelName} WORKS with free credit!`)
    console.log(`Response: ${result.text}`)
    return true
  } catch (error) {
    console.log(`❌ ${modelName} ERROR: ${error.message}`)
    return false
  }
}

async function test() {
  const paidModels = [
    'anthropic/claude-opus-5',
    'openai/gpt-4o',
    'google/gemini-2.0-pro'
  ]

  console.log('🔍 Testing PAID models with free credit...\n')
  console.log('🔑 API Key loaded:', process.env.VERCEL_AI_GATEWAY_API_KEY ? '✅' : '❌')
  
  for (const model of paidModels) {
    await testPaidModel(model)
  }
}

test()
