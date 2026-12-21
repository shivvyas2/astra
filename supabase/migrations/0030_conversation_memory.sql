-- What a conversation knew about the person when it started, kept for the
-- rest of that conversation.
--
-- The memory block sits in the system prompt ahead of the conversation's
-- history. It was rebuilt on every message, and the memory pass that runs
-- after each reply can add a fact or a prediction, so the block changed under
-- a conversation and everything after it (today's sky and the whole history)
-- had to be written to the prompt cache again. Anything learned during the
-- conversation is already in its history, so pinning the block loses nothing
-- and keeps the answers in one conversation reading from the same notes.
--
-- Null until the conversation's first reading. Safe on its own and safe to
-- run twice; the code works without the column (it rebuilds each turn).

alter table public.conversations
  add column if not exists memory_snapshot text;
