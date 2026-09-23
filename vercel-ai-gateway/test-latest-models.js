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
      prompt: 'Say hi in one word',
      maxTokens: 20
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
  const models = [
    // Claude Latest
    'anthropic/claude-opus-5',
    'anthropic/claude-sonnet-4',
    'anthropic/claude-haiku-3',
    'anthropic/claude-3-5-sonnet-20241022',
    
    // GPT Latest
    'openai/gpt-5.6-sol',
    'openai/gpt-5',
    'openai/gpt-5-mini',
    'openai/gpt-4o',
    'openai/gpt-4o-mini',
    'openai/o1',
    'openai/o1-mini',
    
    // Google
    'google/gemini-2.0-flash',
    'google/gemini-2.0-pro',
    'google/gemini-1.5-pro',
    'google/gemini-1.5-flash',
    
    // Meta
    'meta/llama-3.1-70b',
    'meta/llama-3.3-70b',
    
    // Others
    'mistral/mistral-large',
    'xai/grok-3',
    'xai/grok-2',
    'deepseek/deepseek-chat',
    'anthropic/claude-3-opus'
  ]

  console.log('🔍 Testing LATEST & BEST models...\n')
  console.log('🔑 API Key loaded:', process.env.VERCEL_AI_GATEWAY_API_KEY ? '✅' : '❌')
  console.log('🌐 Endpoint: https://ai-gateway.vercel.sh/v1\n')
  console.log('═'.repeat(60))
  
  let working = []
  for (const model of models) {
    const result = await testModel(model)
    if (result) working.push(model)
  }

  console.log('\n\n' + '═'.repeat(60))
  console.log('📊 WORKING MODELS:')
  console.log('═'.repeat(60))
  if (working.length === 0) {
    console.log('❌ No working models found')
  } else {
    working.forEach(m => console.log(`✅ ${m}`))
  }
  
  console.log('\n\n' + '═'.repeat(60))
  console.log('⭐ BEST MODELS TO USE (Recommended):')
  console.log('═'.repeat(60))
  if (working.includes('openai/gpt-5.6-sol')) console.log('   1. openai/gpt-5.6-sol - NEWEST & BEST')
  if (working.includes('openai/gpt-5')) console.log('   2. openai/gpt-5 - Latest GPT')
  if (working.includes('anthropic/claude-opus-5')) console.log('   3. anthropic/claude-opus-5 - Best Claude')
  if (working.includes('openai/gpt-4o')) console.log('   4. openai/gpt-4o - Powerful')
  if (working.includes('google/gemini-2.0-flash')) console.log('   5. google/gemini-2.0-flash - Fast & Free')
  if (working.includes('openai/gpt-4o-mini')) console.log('   6. openai/gpt-4o-mini - Fast & Affordable')
  if (working.includes('anthropic/claude-3-5-sonnet-20241022')) console.log('   7. anthropic/claude-3-5-sonnet - Claude 3.5')
  
  console.log('\n' + '═'.repeat(60))
  console.log(`\n✅ Total working models: ${working.length}/${models.length}`)
}

test()
