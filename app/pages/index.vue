<script setup lang="ts">
type Prize = { id: string; amount: number; remaining: number }
type GameState = { title: string; prizes: Prize[]; spins_left: number; total_remaining: number }

const route = useRoute()
const config = useRuntimeConfig()
const supabase = createClient(config.public.supabaseUrl, config.public.supabaseAnonKey)
const slug = computed(() => String(route.query.game || 'birthday-gift'))
const isAdmin = computed(() => route.query.admin === '1')
const adminToken = ref('')
const playerName = ref('')
const game = ref<GameState | null>(null)
const loading = ref(true)
const spinning = ref(false)
const error = ref('')
const notice = ref('')
const wonAmount = ref<number | null>(null)
const draftTitle = ref('')
const draftPrizes = ref<{ amount: number; quantity: number }[]>([])
const wheelRotation = ref(0)

const availablePrizes = computed(() => game.value?.prizes.filter(p => p.remaining > 0) || [])
const totalRemaining = computed(() => availablePrizes.value.reduce((sum, p) => sum + p.amount * p.remaining, 0))

async function refresh() {
  if (!config.public.supabaseUrl || !config.public.supabaseAnonKey) {
    error.value = 'Supabase is not configured yet. Follow the SETUP.md instructions to connect your database.'
    loading.value = false
    return
  }
  const { data, error: rpcError } = await supabase.rpc('get_gift_game', { p_slug: slug.value })
  if (rpcError) error.value = rpcError.message
  else if (data) {
    game.value = data as GameState
    draftTitle.value = data.title
    draftPrizes.value = data.prizes.map((p: Prize) => ({ amount: p.amount, quantity: p.remaining }))
    error.value = ''
  } else error.value = 'Game not found.'
  loading.value = false
}

async function spin() {
  if (spinning.value || !game.value || !availablePrizes.value.length) return
  spinning.value = true
  error.value = ''
  notice.value = ''
  wonAmount.value = null
  wheelRotation.value += 1440 + Math.floor(Math.random() * 720)
  const { data, error: rpcError } = await supabase.rpc('claim_gift_prize', {
    p_slug: slug.value,
    p_player_name: playerName.value.trim() || 'Guest',
  })
  if (rpcError) {
    error.value = rpcError.message
  } else if (data?.amount !== undefined) {
    wonAmount.value = Number(data.amount)
    notice.value = 'Congratulations! Your prize has been claimed.'
    await refresh()
  }
  spinning.value = false
}

function addPrize() { draftPrizes.value.push({ amount: 100, quantity: 1 }) }
function removePrize(index: number) { draftPrizes.value.splice(index, 1) }

async function saveSettings() {
  error.value = ''
  notice.value = ''
  const cleaned = draftPrizes.value.filter(p => Number(p.amount) > 0 && Number(p.quantity) > 0)
  if (!adminToken.value.trim()) { error.value = 'Enter your admin password.'; return }
  if (!cleaned.length) { error.value = 'Add at least one prize.'; return }
  const { error: rpcError } = await supabase.rpc('admin_update_gift_game', {
    p_slug: slug.value,
    p_admin_token: adminToken.value,
    p_title: draftTitle.value.trim() || 'Spin & Win!',
    p_prizes: cleaned,
  })
  if (rpcError) error.value = rpcError.message
  else { notice.value = 'Game settings saved!'; await refresh() }
}

async function resetGame() {
  if (!adminToken.value.trim()) { error.value = 'Enter your admin password first.'; return }
  const { error: rpcError } = await supabase.rpc('admin_reset_gift_game', { p_slug: slug.value, p_admin_token: adminToken.value })
  if (rpcError) error.value = rpcError.message
  else { notice.value = 'Game reset.'; await refresh() }
}

async function copyLink() {
  const url = `${window.location.origin}${window.location.pathname}?game=${encodeURIComponent(slug.value)}`
  await navigator.clipboard.writeText(url)
  notice.value = 'Player link copied!'
}

let syncTimer: ReturnType<typeof setInterval> | undefined
onMounted(async () => {
  await refresh()
  if (config.public.supabaseUrl && config.public.supabaseAnonKey) syncTimer = setInterval(() => { if (!spinning.value) refresh() }, 2500)
})
onUnmounted(() => { if (syncTimer) clearInterval(syncTimer) })
</script>

<template>
  <main class="min-h-screen px-4 py-8 sm:py-12">
    <div class="mx-auto max-w-2xl">
      <header class="mb-8 text-center">
        <div class="mb-3 text-4xl">🎁</div>
        <p class="text-xs font-bold uppercase tracking-[0.25em] text-rose-400">A little surprise for you</p>
        <h1 class="mt-2 text-4xl font-black tracking-tight text-rose-950 sm:text-5xl">{{ game?.title || 'Spin & Win!' }}</h1>
        <p class="mt-3 text-sm text-stone-500">One spin, one surprise. Good luck!</p>
      </header>

      <section v-if="loading" class="rounded-3xl bg-white p-8 text-center shadow-sm">Loading your gift…</section>
      <section v-else class="rounded-3xl border border-rose-100 bg-white p-5 shadow-xl shadow-rose-100/50 sm:p-8">
        <div v-if="!isAdmin" class="text-center">
          <div class="relative mx-auto mb-6 flex h-64 w-64 items-center justify-center sm:h-72 sm:w-72">
            <div class="absolute -top-1 z-10 text-3xl text-rose-700">▼</div>
            <div class="wheel h-full w-full rounded-full border-[10px] border-rose-100 shadow-inner" :style="{ transform: `rotate(${wheelRotation}deg)` }">
              <div class="absolute inset-0 flex items-center justify-center"><div class="rounded-full border-4 border-white bg-rose-600 px-4 py-3 text-sm font-black text-white shadow">SPIN</div></div>
            </div>
          </div>
          <label class="mx-auto mb-4 block max-w-xs text-left text-xs font-bold uppercase tracking-wider text-stone-500">Your name (optional)
            <input v-model="playerName" maxlength="50" placeholder="Enter your name" class="mt-2 w-full rounded-xl border border-stone-200 px-4 py-3 text-base outline-none focus:border-rose-400" />
          </label>
          <button :disabled="spinning || !availablePrizes.length" class="rounded-full bg-rose-600 px-10 py-4 text-lg font-extrabold text-white shadow-lg shadow-rose-200 transition hover:-translate-y-0.5 hover:bg-rose-700 disabled:cursor-not-allowed disabled:bg-stone-300" @click="spin">
            {{ spinning ? 'Spinning…' : availablePrizes.length ? 'Spin for your gift!' : 'All prizes claimed!' }}
          </button>
          <div v-if="wonAmount !== null" class="mt-6 rounded-2xl bg-rose-50 p-5">
            <p class="text-sm font-semibold text-rose-500">YOU WON</p>
            <p class="mt-1 text-5xl font-black text-rose-700">₱{{ wonAmount.toLocaleString('en-PH') }}</p>
            <p class="mt-2 text-sm text-stone-600">Please message the gift giver to receive your prize. 💗</p>
          </div>
          <div class="mt-7 grid grid-cols-2 gap-3 text-left sm:grid-cols-3">
            <div class="rounded-xl bg-rose-50 p-3"><p class="text-xs text-stone-500">Prizes left</p><p class="text-xl font-black text-rose-800">{{ game?.spins_left ?? 0 }}</p></div>
            <div class="rounded-xl bg-rose-50 p-3"><p class="text-xs text-stone-500">Prize value left</p><p class="text-xl font-black text-rose-800">₱{{ totalRemaining.toLocaleString('en-PH') }}</p></div>
            <div class="col-span-2 rounded-xl bg-rose-50 p-3 sm:col-span-1"><p class="text-xs text-stone-500">Available amounts</p><p class="text-sm font-bold text-rose-800">{{ availablePrizes.map(p => `₱${p.amount} (${p.remaining})`).join(' · ') || 'None' }}</p></div>
          </div>
        </div>

        <div v-else class="space-y-5">
          <div><p class="text-xs font-bold uppercase tracking-widest text-rose-400">Admin controls</p><h2 class="mt-1 text-2xl font-black">Customize your wheel</h2><p class="mt-1 text-sm text-stone-500">Changes are shared with everyone using this game link.</p></div>
          <label class="block text-sm font-semibold">Game title<input v-model="draftTitle" class="mt-2 w-full rounded-xl border border-stone-200 px-4 py-3 font-normal" /></label>
          <label class="block text-sm font-semibold">Admin password<input v-model="adminToken" type="password" autocomplete="current-password" placeholder="Your private admin password" class="mt-2 w-full rounded-xl border border-stone-200 px-4 py-3 font-normal" /></label>
          <div class="space-y-3"><div class="flex items-center justify-between"><h3 class="font-bold">Prize amounts & quantities</h3><button class="text-sm font-bold text-rose-600" @click="addPrize">+ Add prize</button></div>
            <div v-for="(prize, index) in draftPrizes" :key="index" class="grid grid-cols-[1fr_1fr_auto] items-center gap-2">
              <label class="text-xs text-stone-500">Amount (₱)<input v-model.number="prize.amount" type="number" min="1" class="mt-1 w-full rounded-lg border border-stone-200 px-3 py-2 text-base text-stone-900" /></label>
              <label class="text-xs text-stone-500">Quantity<input v-model.number="prize.quantity" type="number" min="0" class="mt-1 w-full rounded-lg border border-stone-200 px-3 py-2 text-base text-stone-900" /></label>
              <button class="mt-5 rounded-lg px-3 py-2 text-rose-600 hover:bg-rose-50" aria-label="Remove prize" @click="removePrize(index)">✕</button>
            </div>
          </div>
          <div class="rounded-xl bg-rose-50 p-4 text-sm"><div class="flex justify-between"><span>Remaining prize count</span><strong>{{ draftPrizes.reduce((s,p) => s + Math.max(0, Number(p.quantity) || 0), 0) }}</strong></div><div class="mt-1 flex justify-between"><span>Total prize value</span><strong>₱{{ draftPrizes.reduce((s,p) => s + Math.max(0, Number(p.amount) || 0) * Math.max(0, Number(p.quantity) || 0), 0).toLocaleString('en-PH') }}</strong></div></div>
          <div class="flex flex-wrap gap-3"><button class="rounded-xl bg-rose-600 px-5 py-3 font-bold text-white hover:bg-rose-700" @click="saveSettings">Save changes</button><button class="rounded-xl border border-stone-200 px-5 py-3 font-bold" @click="resetGame">Reset prizes</button><button class="rounded-xl border border-stone-200 px-5 py-3 font-bold" @click="copyLink">Copy player link</button></div>
          <p class="text-xs text-stone-400">Keep your admin password private. Players should receive the link without <code>&admin=1</code>.</p>
        </div>
      </section>
      <p v-if="error" class="mt-4 rounded-xl bg-red-50 p-3 text-sm text-red-700">{{ error }}</p>
      <p v-if="notice" class="mt-4 rounded-xl bg-emerald-50 p-3 text-sm text-emerald-700">{{ notice }}</p>
      <footer class="mt-6 text-center text-xs text-stone-400">Made with love · Good luck! ✨</footer>
    </div>
  </main>
</template>

<style scoped>
.wheel {
  background: conic-gradient(#fb7185 0deg 51.43deg, #fda4af 51.43deg 102.86deg, #f9a8d4 102.86deg 154.29deg, #fbcfe8 154.29deg 205.72deg, #fecdd3 205.72deg 257.15deg, #fda4af 257.15deg 308.58deg, #fb7185 308.58deg 360deg);
  transition: transform 3.2s cubic-bezier(.12,.72,.12,1);
}
</style>
