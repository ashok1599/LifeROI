import { CoordinateStrippedPayload, HttpError } from '@life-roi/shared';

const SYSTEM_INSTRUCTION =
  'You are LifeROI, a concise, insightful personal time auditor. ' +
  "Answer the user's question strictly based on the coordinate-stripped " +
  'stay points and transit legs JSON provided. Highlight patterns in time ' +
  'allocation, commuting cost, and energy/mood where relevant. ' +
  'Keep answers clear, specific, and grounded in the numbers.';

export interface GeminiClient {
  ask(params: {
    question: string;
    payload: CoordinateStrippedPayload;
    apiKey: string;
  }): Promise<string>;
}

export class RestGeminiClient implements GeminiClient {
  constructor(private readonly model = 'gemini-2.5-flash') {}

  async ask(params: {
    question: string;
    payload: CoordinateStrippedPayload;
    apiKey: string;
  }): Promise<string> {
    const jsonSummary = JSON.stringify(params.payload, null, 2);
    const prompt = `Here is my coordinate-stripped LifeROI activity log:\n\`\`\`json\n${jsonSummary}\n\`\`\`\n\nQuestion: ${params.question}`;

    const url = `https://generativelanguage.googleapis.com/v1beta/models/${this.model}:generateContent?key=${encodeURIComponent(params.apiKey)}`;
    const resp = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        systemInstruction: {
          parts: [{ text: SYSTEM_INSTRUCTION }],
        },
        contents: [
          {
            role: 'user',
            parts: [{ text: prompt }],
          },
        ],
      }),
    });

    if (!resp.ok) {
      const errText = await resp.text();
      throw new HttpError(
        502,
        `Gemini API request failed (${resp.status}): ${errText}`,
      );
    }

    const data = (await resp.json()) as {
      candidates?: Array<{
        content?: { parts?: Array<{ text?: string }> };
      }>;
    };

    const text =
      data.candidates?.[0]?.content?.parts?.[0]?.text?.trim() ??
      'I could not generate an answer from your recent activity log.';
    return text;
  }
}
