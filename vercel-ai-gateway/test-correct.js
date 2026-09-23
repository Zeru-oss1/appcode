import dotenv from 'dotenv'

dotenv.config()

const apiKey = process.env.VERCEL_AI_GATEWAY_API_KEY

async function test() {
  try {
    console.log('🚀 Testing Vercel AI Gateway...')
    console.log('🔑 API Key:', apiKey.substring(0, 10) + '...')
    
    const response = await fetch('https://api.vercel.com/api/ai/models/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        model: 'anthropic/claude-3-5-sonnet-20241022',
        messages: [
          {
            role: 'user',
            content: 'Say hello in one sentence!'
          }
        ],
        max_tokens: 100
      })
    })

    console.log('📡 Response status:', response.status)
    
    const data = await response.json()
    
    if (response.ok) {
      console.log('✅ Success!')
      console.log('Response:', data.choices?.[0]?.message?.content || data)
    } else {
      console.log('❌ API Error:', data)
    }
  } catch (error) {
    console.log('❌ Error:', error.message)
  }
}

test()
