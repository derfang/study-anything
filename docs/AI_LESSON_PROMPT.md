# AI Lesson-to-Questions Prompt & JSON Schema

Use this prompt whenever you ask an AI (or Antigravity) to convert a math/engineering lesson into bite-sized **StudyAnything** questions.

---

## Copyable AI Prompt

```text
Turn the lesson notes below into a StudyAnything Lesson JSON pack so I don't forget the formulas, edge cases, and big-picture intuition.

Rules:
1. Output ONLY valid JSON (no markdown commentary outside the JSON block).
2. Use LaTeX math wrapped in $...$ for inline math and $$...$$ for display formulas. Escape backslashes properly inside JSON strings (e.g., "\\frac{a}{b}", "\\sum_{i}").
3. Create a balanced mix of these question types:
   - "formula_tf": Show a formula in "formula" that is either exact OR has a subtle realistic trap (sign flip, wrong denominator, missing log base, rho vs 1-rho, swapped conditioning). Options must be True and False, with "trapNote" explaining the exact trap.
   - "formula_mcq": Ask to pick the exact true formula among 3-4 close look-alike distractors.
   - "concept_mcq": Test key definitions, assumptions, boundary conditions, or theorems.
   - "strategy_mcq": Grand Idea / Problem-Solving — given a problem setup, ask which theorem, law, or trick unlocks it.
   - "short_recall": Quick self-graded active recall question with a concise "answerText".
   - "grand_idea_recall": Macro perspective / intuition behind a formula or derivation ("Why does this formula take this shape?"), with "answerText".
4. Keep every question bite-sized (15-45 seconds to answer).
5. Always fill "explanation" and, where helpful, "grandIdea" (1-2 sentence macro takeaway).

JSON Schema:
{
  "id": "lesson_slug",
  "courseId": "course_slug",
  "title": "Lesson Title",
  "summary": "1-sentence summary of the lesson",
  "order": 1,
  "questions": [
    {
      "id": "course_slug:lesson_slug:q1",
      "type": "formula_tf",
      "prompt": "Is this formula for ... always true?",
      "formula": "$$H(X) = -\\sum_{x} p(x) \\log_2 p(x)$$",
      "options": [
        { "id": "t", "text": "True", "isCorrect": true },
        { "id": "f", "text": "False", "isCorrect": false, "trapNote": "Explain the trap if false." }
      ],
      "explanation": "Clear explanation.",
      "grandIdea": "Macro intuition takeaway.",
      "tags": ["entropy", "formula"]
    }
  ]
}
```
