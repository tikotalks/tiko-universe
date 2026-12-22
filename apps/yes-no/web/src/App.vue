<script setup lang="ts">
import { computed, h, inject, markRaw, nextTick, onMounted, ref, watch } from 'vue'
import { useBemm } from 'bemm'
import { Icon, Popup, type PopupService } from '@sil/ui'
import { IdentityClient } from '@tiko/identity'
import { TikoDataClient, type TikoColorName, type YesNoSettings, type YesNoState } from '@tiko/data'
import { createI18n, createTikoIdentityLabels, createTikoShellLabels, normalizeTikoLanguage, tikoI18nKeys, tikoLanguageOptions, type TikoLanguage } from '@tiko/i18n'
import {
  TikoAppShell,
  TikoEditBadge,
  TikoSegmentedControl,
  TikoSettingsPanel,
  TikoSquareTile,
  createTikoTtsClient,
  injectAppMeta,
  normalizeTikoColorMode,
  readTikoLocalJson,
  resolveTikoAppApiBaseUrl,
  resolveTikoContentApiBaseUrl,
  resolveTikoIdentityBaseUrl,
  tikoContentImageRefUrl,
  tikoColors,
  useTikoAppDataRuntime,
  useTikoColorModeEffect,
  useTikoI18nRuntime,
  useIdentityRuntime,
  writeTikoLocalJson,
  type IdentityRuntimeState,
  type TikoAppConfig,
  type TikoColorMode
} from '@tiko/ui'
import { appConfig } from './appConfig'
import type { AnswerSet, AnswerTile, AnswerTileInput, PersistedYesNo } from './types'
import { isUserOwned, useYesNoStore } from './composables/useYesNoStore'
import YesNoAnswerTileSheet from './components/YesNoAnswerTileSheet.vue'
import YesNoAnswerTilesSheet from './components/YesNoAnswerTilesSheet.vue'
import './styles.scss'

const storageKey = 'tiko:yes-no'
const appId = 'yes-no' as const
const apiBaseUrl = resolveTikoAppApiBaseUrl()
const contentBaseUrl = resolveTikoContentApiBaseUrl()
const identityBaseUrl = resolveTikoIdentityBaseUrl()
const bemm = useBemm('yes-no-app', { return: 'string', includeBaseClass: true })

type SpeakStatus = 'idle' | 'speaking' | 'fallback' | 'error'
type SentenceSpeechState = 'idle' | 'generating' | 'playing'
type LabelSize = 'small' | 'medium' | 'large'

interface AppConfigResponse {
  config?: Partial<TikoAppConfig>
}

function toAnswerId(value: unknown): string {
  return typeof value === 'string' ? value : ''
}

function toHistory(value: unknown): string[] {
  return Array.isArray(value) ? value.map(toAnswerId).filter(Boolean).slice(0, 6) : []
}

function clampIndex(value: unknown): number {
  return typeof value === 'number' && Number.isFinite(value)
    ? Math.min(2, Math.max(0, Math.round(value)))
    : 2
}

function colorTokenToHex(color: string | undefined, fallback: string) {
  if (!color) return fallback
  if (color.startsWith('#')) return color
  return tikoColors.find(item => item.name === color)?.hex ?? fallback
}

function answerImageSrc(answer: AnswerTile): string {
  return answer.imageRef ? tikoContentImageRefUrl(answer.imageRef, contentBaseUrl) : ''
}

function answerLabel(answer: string) {
  return choices.value.find(choice => choice.id === answer)?.label ?? ''
}

function localizeDefaultAnswer(answer: AnswerTile): AnswerTile {
  const semanticLabel = answer.id === 'yes'
    ? labels.value.yes
    : answer.id === 'no'
      ? labels.value.no
      : undefined
  const label = answer.labelTranslations?.[language.value] ?? semanticLabel ?? answer.label
  const speech = answer.speechTranslations?.[language.value] ?? semanticLabel ?? answer.speech ?? label
  return { ...answer, label, speech }
}

const stored = readTikoLocalJson<PersistedYesNo>(storageKey, {})
const i18n = createI18n({ app: appId, language: normalizeTikoLanguage(stored.language) })
const language = ref<TikoLanguage>(normalizeTikoLanguage(stored.language))
const colorMode = ref<TikoColorMode>(normalizeTikoColorMode(stored.colorMode))
const labelSizeIndex = ref(clampIndex(stored.labelSizeIndex))
const latestAnswerId = ref<string>(toAnswerId(stored.latestAnswerId ?? stored.latestAnswer))
const answerHistory = ref<string[]>(toHistory(stored.answerHistory))
const defaultAnswers = ref<AnswerTile[]>([])
const customAnswers = ref<AnswerTile[]>(Array.isArray(stored.answers) ? stored.answers : [])
const runtimeAppConfig = ref<TikoAppConfig>({ ...appConfig })
const settingsOpen = ref(false)
const historyOpen = ref(false)
const editMode = ref(false)
const answeredId = ref('')
let answeredTimer: ReturnType<typeof setTimeout> | undefined
const sentence = ref(stored.sentence || i18n.t(tikoI18nKeys.yesNo.sentence.default))
const speakStatus = ref<SpeakStatus>('idle')
const sentenceSpeechState = ref<SentenceSpeechState>('idle')
const sessionToken = ref<string>('')
const userId = ref<string>('')
const accountEmail = ref<string>('')
const accountEmailVerified = ref(false)
const displayName = ref('')
const parentMode = ref(true)
const childModeEnabled = ref(false)
const pinConfigured = ref(false)
const bootstrapped = ref(false)
const tts = createTikoTtsClient()
const identityClient = new IdentityClient({ baseUrl: identityBaseUrl, credentials: 'include' })
const dataClient = new TikoDataClient({ baseUrl: apiBaseUrl })

const runtimeState: IdentityRuntimeState = {
  sessionToken,
  userId,
  accountEmail,
  accountEmailVerified,
  displayName,
  parentMode,
  childModeEnabled,
  pinConfigured,
}
const runtime = useIdentityRuntime({ identityClient, state: runtimeState, deviceName: 'Yes No web', labels: () => createTikoIdentityLabels(i18n.t) })
const popup = inject<PopupService>('popupService')!

const store = useYesNoStore({
  storageKey,
  sessionToken,
  readStored: () => readTikoLocalJson<PersistedYesNo>(storageKey, {}),
  writeStored: (state) => writeTikoLocalJson(storageKey, state),
})

const dataRuntime = useTikoAppDataRuntime<typeof appId, YesNoSettings, YesNoState>({
  app: appId,
  sessionToken,
  bootstrapped,
  dataClient,
  readSettings: () => ({
    language: language.value,
    colorMode: colorMode.value,
    spokenPrompt: sentence.value,
    labelSizeIndex: labelSizeIndex.value,
  }),
  readState: () => ({
    prompt: sentence.value,
    lastAnswer: latestAnswerId.value || null,
    answerHistory: answerHistory.value,
    answers: customAnswers.value,
    answerSets: store.answerSets.value,
    selectedSetId: store.selectedSetId.value ?? null,
  }),
  applySettings,
  applyState,
})

const defaultSentence = computed(() => {
  return i18n.t(tikoI18nKeys.yesNo.sentence.default)
})

const labels = computed(() => {
  return {
    appName: i18n.t(tikoI18nKeys.yesNo.appName),
    sentenceLabel: i18n.t(tikoI18nKeys.yesNo.sentence.label),
    reset: i18n.t(tikoI18nKeys.yesNo.sentence.reset),
    speak: i18n.t(tikoI18nKeys.yesNo.sentence.speak),
    yes: i18n.t(tikoI18nKeys.yesNo.answers.yes),
    no: i18n.t(tikoI18nKeys.yesNo.answers.no),
    latest: i18n.t(tikoI18nKeys.yesNo.latestAnswer),
    historyLabel: i18n.t(tikoI18nKeys.yesNo.history.label),
    historyTitle: i18n.t(tikoI18nKeys.yesNo.history.title),
    historyEmpty: i18n.t(tikoI18nKeys.yesNo.history.empty),
    fallback: i18n.t(tikoI18nKeys.yesNo.status.browserVoiceFallback),
    speechError: i18n.t(tikoI18nKeys.yesNo.status.speechError),
    settings: i18n.t(tikoI18nKeys.common.settings),
    edit: i18n.t(tikoI18nKeys.common.edit),
    done: i18n.t(tikoI18nKeys.common.done),
    addAnswer: i18n.t(tikoI18nKeys.yesNo.tileEditor.addTile),
    shell: createTikoShellLabels(i18n.t),
    answerTiles: i18n.t(tikoI18nKeys.yesNo.settings.answerTiles),
    answerTilesDefault: i18n.t(tikoI18nKeys.yesNo.settings.answerTilesDefault),
    labelSize: i18n.t(tikoI18nKeys.yesNo.settings.labelSize),
    small: i18n.t(tikoI18nKeys.common.size.small),
    medium: i18n.t(tikoI18nKeys.common.size.medium),
    large: i18n.t(tikoI18nKeys.common.size.large),
    settingsPanel: {
      settings: i18n.t(tikoI18nKeys.common.settings),
      appearance: i18n.t(tikoI18nKeys.common.appearance),
      appPreferences: i18n.t(tikoI18nKeys.common.appPreferences),
      language: i18n.t(tikoI18nKeys.common.language),
      colorMode: i18n.t(tikoI18nKeys.common.colorMode),
      light: i18n.t(tikoI18nKeys.common.colorModeOptions.light),
      dark: i18n.t(tikoI18nKeys.common.colorModeOptions.dark),
      system: i18n.t(tikoI18nKeys.common.colorModeOptions.system),
    },
    sheet: {
      title: i18n.t(tikoI18nKeys.yesNo.tileEditor.title),
      subtitle: i18n.t(tikoI18nKeys.yesNo.tileEditor.subtitle),
      empty: i18n.t(tikoI18nKeys.yesNo.tileEditor.empty),
      save: i18n.t(tikoI18nKeys.yesNo.tileEditor.save),
      addSet: i18n.t(tikoI18nKeys.yesNo.sheet.addSet),
      newSet: i18n.t(tikoI18nKeys.yesNo.sheet.newSet),
      editSet: i18n.t(tikoI18nKeys.yesNo.sheet.editSet),
      setName: i18n.t(tikoI18nKeys.yesNo.sheet.setName),
      setNamePlaceholder: i18n.t(tikoI18nKeys.yesNo.sheet.setNamePlaceholder),
      description: i18n.t(tikoI18nKeys.yesNo.sheet.description),
      descriptionPlaceholder: i18n.t(tikoI18nKeys.yesNo.sheet.descriptionPlaceholder),
      color: i18n.t(tikoI18nKeys.yesNo.sheet.color),
      image: i18n.t(tikoI18nKeys.yesNo.sheet.image),
      changeImage: i18n.t(tikoI18nKeys.yesNo.sheet.changeImage),
      addImage: i18n.t(tikoI18nKeys.yesNo.sheet.addImage),
      pickImage: i18n.t(tikoI18nKeys.yesNo.sheet.pickImage),
      search: i18n.t(tikoI18nKeys.yesNo.sheet.search),
      searching: i18n.t(tikoI18nKeys.yesNo.sheet.searching),
      searchImages: i18n.t(tikoI18nKeys.yesNo.sheet.searchImages),
      typeToSearch: i18n.t(tikoI18nKeys.yesNo.sheet.typeToSearch),
      cancel: i18n.t(tikoI18nKeys.yesNo.sheet.cancel),
      tiles: i18n.t(tikoI18nKeys.yesNo.sheet.tiles),
      tilesEmpty: i18n.t(tikoI18nKeys.yesNo.sheet.tilesEmpty),
      tileCount: i18n.t(tikoI18nKeys.yesNo.sheet.tileCount),
      select: i18n.t(tikoI18nKeys.yesNo.sheet.select),
      delete: i18n.t(tikoI18nKeys.yesNo.sheet.delete),
      readonlySet: i18n.t(tikoI18nKeys.yesNo.sheet.readonlySet),
      newTile: i18n.t(tikoI18nKeys.yesNo.sheet.newTile),
      editTile: i18n.t(tikoI18nKeys.yesNo.sheet.editTile),
      name: i18n.t(tikoI18nKeys.yesNo.sheet.name),
      namePlaceholder: i18n.t(tikoI18nKeys.yesNo.sheet.namePlaceholder),
      spokenText: i18n.t(tikoI18nKeys.yesNo.sheet.spokenText),
      whatShouldBeSpoken: i18n.t(tikoI18nKeys.yesNo.sheet.whatShouldBeSpoken),
      addTile: i18n.t(tikoI18nKeys.yesNo.tileEditor.addTile),
    },
  }
})

const shellAppName = computed(() => runtimeAppConfig.value.title || labels.value.appName)

const hardcodedAnswers = computed<AnswerTile[]>(() => [
  { id: 'yes', label: labels.value.yes, speech: labels.value.yes, color: 'green', icon: 'ui/check-fat', imageRef: 'c8bfb9e8-0427-4cd9-89e2-74e09d20b8ec' },
  { id: 'no', label: labels.value.no, speech: labels.value.no, color: 'red', icon: 'wayfinding/cross', imageRef: 'c3c40f22-8968-413c-82d5-8cbd5bf57c55' }
])

const defaultChoices = computed<AnswerTile[]>(() => {
  void language.value
  if (!defaultAnswers.value.length) return hardcodedAnswers.value
  return defaultAnswers.value.map(localizeDefaultAnswer)
})

const selectedSetAnswers = computed<AnswerTile[]>(() => {
  void language.value
  const set = store.selectedSet.value
  if (!set?.answers?.length) return []
  return set.answers.map(localizeDefaultAnswer)
})

const choices = computed<AnswerTile[]>(() => {
  if (selectedSetAnswers.value.length) return selectedSetAnswers.value
  if (customAnswers.value.length) return customAnswers.value
  return defaultChoices.value
})

const selectedSetName = computed(() => store.selectedSet.value?.title ?? labels.value.answerTilesDefault)
const labelSize = computed<LabelSize>(() => labelSizeIndex.value === 0 ? 'small' : labelSizeIndex.value === 1 ? 'medium' : 'large')

const headerActions = computed(() => {
  if (!parentMode.value) return []
  if (editMode.value) return [{ id: 'done', label: labels.value.done, icon: 'ui/check-fat', active: true }]
  return [
    { id: 'history', label: labels.value.historyTitle, icon: 'ui/clock', active: historyOpen.value },
    { id: 'edit', label: labels.value.edit, icon: 'ui/edit-fat', active: false },
    { id: 'settings', label: labels.value.settings, icon: 'ui/settings-dual', active: settingsOpen.value }
  ]
})

const canSpeakSentence = computed(() => sentence.value.trim().length > 0)
const latestAnswerLabel = computed(() => {
  void language.value
  return answerLabel(latestAnswerId.value)
})
const answerHistoryLabels = computed(() => {
  void language.value
  return answerHistory.value.map(answerLabel)
})

function saveLocalFallback() {
  writeTikoLocalJson(storageKey, {
    language: language.value,
    colorMode: colorMode.value,
    sentence: sentence.value,
    latestAnswerId: latestAnswerId.value || null,
    answerHistory: answerHistory.value,
    answers: customAnswers.value,
    answerSets: store.answerSets.value,
    selectedSetId: store.selectedSetId.value,
    labelSizeIndex: labelSizeIndex.value,
  })
}

function applySettings(settings: YesNoSettings) {
  language.value = normalizeTikoLanguage(settings.language)
  colorMode.value = normalizeTikoColorMode(settings.colorMode)
  sentence.value = typeof settings.spokenPrompt === 'string' && settings.spokenPrompt.trim() ? settings.spokenPrompt : defaultSentence.value
  labelSizeIndex.value = typeof settings.labelSizeIndex === 'number'
    ? clampIndex(settings.labelSizeIndex)
    : labelSizeIndex.value
}

function applyState(state: YesNoState) {
  latestAnswerId.value = toAnswerId(state.lastAnswer)
  answerHistory.value = toHistory(state.answerHistory)
  customAnswers.value = Array.isArray(state.answers) ? state.answers as AnswerTile[] : []
  if (Array.isArray(state.answerSets) && state.answerSets.length) {
    store.answerSets.value = state.answerSets as unknown as AnswerSet[]
    if (typeof state.selectedSetId === 'string' && state.selectedSetId) {
      store.selectedSetId.value = state.selectedSetId
    }
  }
}

async function loadDefaultContent() {
  try {
    await store.loadContent(language.value)
    defaultAnswers.value = store.selectedSet.value?.answers ?? []
  } catch {
    // Keep built-in fallbacks active when content-api is unavailable.
  }
}

async function loadAppConfig() {
  try {
    const response = await fetch(`${apiBaseUrl}/apps/config/${appId}`)
    if (!response.ok) return
    const body = await response.json() as AppConfigResponse
    if (!body.config || typeof body.config !== 'object') return
    runtimeAppConfig.value = { ...appConfig, ...body.config, id: appId }
    injectAppMeta(runtimeAppConfig.value)
  } catch {
    // Keep generated appConfig active when the config endpoint is unavailable.
  }
}

useTikoI18nRuntime({ app: appId, language, i18n, onLanguageChange: loadDefaultContent })

useTikoColorModeEffect(colorMode)

watch([language, colorMode, sentence, labelSizeIndex], () => {
  saveLocalFallback()
  void dataRuntime.persistSettingsRemote()
})

watch([latestAnswerId, answerHistory], () => {
  saveLocalFallback()
  void dataRuntime.persistStateRemote()
}, { deep: true })

watch([() => store.answerSets.value, () => store.selectedSetId.value], () => {
  saveLocalFallback()
  void dataRuntime.persistStateRemote()
}, { deep: true })

function openAnswerTilesSheet() {
  popup.showPopup({
    id: 'yes-no-answer-tiles',
    closePopups: true,
    title: '',
    component: markRaw({
      setup() {
        return () => h(YesNoAnswerTilesSheet, {
          answerSets: store.answerSets.value,
          selectedSetId: store.selectedSetId.value,
          contentBaseUrl: store.contentBaseUrl,
          labels: labels.value.sheet,
          onClose: popup.closeAllPopups,
          onSelect: (id: string) => store.selectSet(id),
          onCreateSet: async (value) => {
            await store.createSet(value)
          },
          onUpdateSet: async (id: string, value) => {
            await store.updateSet(id, value)
          },
          onDeleteSet: async (id: string) => {
            await store.deleteSet(id)
          },
        })
      },
    }),
    config: {
      position: 'center',
      canClose: true,
      background: true,
      width: '30rem',
    },
  })
}

onMounted(async () => {
  void loadAppConfig()
  try {
    await runtime.bootstrapIdentity()
    await runtime.loadProfile()
    await dataRuntime.hydrateRemoteData()
    await loadDefaultContent()
  } catch {
    // Keep the child-facing local flow available when API bootstrap is offline.
  } finally {
    bootstrapped.value = true
    saveLocalFallback()
  }
})

async function speak(text: string) {
  const trimmed = text.trim()
  if (!trimmed) return
  speakStatus.value = 'speaking'
  try {
    const result = await tts.speak({ text: trimmed, language: language.value })
    speakStatus.value = result.metadata?.fallbackUsed ? 'fallback' : 'idle'
  } catch {
    speakStatus.value = 'error'
  }
}

function waitForAudioEnd(audio: Pick<EventTarget, 'addEventListener'>): Promise<void> {
  return new Promise((resolve) => {
    const done = () => resolve()
    audio.addEventListener('ended', done, { once: true })
    audio.addEventListener('error', done, { once: true })
  })
}

async function speakSentence() {
  const trimmed = sentence.value.trim()
  if (sentenceSpeechState.value !== 'idle' || !trimmed) return
  sentenceSpeechState.value = 'generating'
  speakStatus.value = 'speaking'
  try {
    const result = await tts.getAudio({ text: trimmed, language: language.value })
    if (result.audioUrl) {
      const audio = new Audio(result.audioUrl)
      sentenceSpeechState.value = 'playing'
      await audio.play()
      await waitForAudioEnd(audio)
      speakStatus.value = result.metadata?.fallbackUsed ? 'fallback' : 'idle'
      return
    }

    sentenceSpeechState.value = 'playing'
    await tts.speak({ text: trimmed, language: language.value })
    speakStatus.value = result.metadata?.fallbackUsed ? 'fallback' : 'idle'
  } catch {
    speakStatus.value = 'error'
  } finally {
    sentenceSpeechState.value = 'idle'
  }
}

async function answer(id: string) {
  if (editMode.value) return
  const choice = choices.value.find((item) => item.id === id)
  if (!choice) return
  await flashAnswered(choice.id)
  latestAnswerId.value = choice.id
  answerHistory.value = [choice.id, ...answerHistory.value].slice(0, 6)
  await speak(choice.speech || choice.label)
}

/** Restarts the press-confirmation animation, also when the same tile is tapped twice. */
async function flashAnswered(id: string) {
  if (answeredTimer) clearTimeout(answeredTimer)
  answeredId.value = ''
  await nextTick()
  answeredId.value = id
  answeredTimer = setTimeout(() => { answeredId.value = '' }, 480)
}

function headerAction(id: string) {
  if (id === 'settings') settingsOpen.value = !settingsOpen.value
  if (id === 'history') historyOpen.value = !historyOpen.value
  if (id === 'edit') startEditMode()
  if (id === 'done') editMode.value = false
}

function startEditMode() {
  settingsOpen.value = false
  historyOpen.value = false
  editMode.value = true
}

/**
 * Answers are only editable inside a set the user owns. Built-in sets (and the offline
 * fallback answers) are copied into a user-owned set on the first change, so a parent
 * never has to build their answers from scratch to rename one button.
 *
 * @returns The id of the set edits should be written to, or null when it could not be created.
 */
async function ensureEditableSetId(): Promise<string | null> {
  const current = store.selectedSet.value
  if (current && isUserOwned(current.id)) return current.id
  const source = choices.value
  const id = await store.createSet({
    title: current?.title || selectedSetName.value,
    color: (current?.color as TikoColorName) ?? 'teal',
    ...(current?.imageRef ? { imageRef: current.imageRef } : {}),
  })
  if (!id) return null
  for (const tile of source) {
    await store.createTile(id, {
      label: tile.label,
      speech: tile.speech || tile.label,
      ...(tile.color ? { color: tile.color } : {}),
      ...(tile.imageRef ? { imageRef: tile.imageRef } : {}),
      ...(tile.icon ? { icon: tile.icon } : {}),
    })
  }
  return id
}

function tileAt(setId: string, index: number): AnswerTile | undefined {
  return store.answerSets.value.find(set => set.id === setId)?.answers[index]
}

async function saveAnswer(index: number | null, value: AnswerTileInput) {
  const setId = await ensureEditableSetId()
  if (!setId) return
  if (index === null) {
    await store.createTile(setId, value)
    return
  }
  const tile = tileAt(setId, index)
  if (!tile) return
  await store.updateTile(setId, tile.id, value)
}

async function removeAnswer(index: number) {
  const setId = await ensureEditableSetId()
  if (!setId) return
  const tile = tileAt(setId, index)
  if (!tile) return
  await store.deleteTile(setId, tile.id)
}

/** @param index Position of the answer to edit, or null to add a new one. */
function openAnswerEditor(index: number | null) {
  const existing = index === null ? undefined : choices.value[index]
  popup.showPopup({
    id: 'yes-no-answer-tile',
    closePopups: true,
    title: '',
    component: markRaw({
      setup() {
        return () => h(YesNoAnswerTileSheet, {
          mode: existing ? 'edit' : 'add',
          set: {
            id: store.selectedSetId.value ?? 'draft',
            title: selectedSetName.value,
            color: (store.selectedSet.value?.color as TikoColorName) ?? 'teal',
            order: 0,
            answers: choices.value,
          },
          ...(existing ? { tile: existing } : {}),
          deletable: Boolean(existing) && choices.value.length > 1,
          labels: labels.value.sheet,
          onSubmit: (value: AnswerTileInput) => {
            void saveAnswer(index, value)
            popup.closeAllPopups()
          },
          onRemove: () => {
            if (index !== null) void removeAnswer(index)
            popup.closeAllPopups()
          },
          onCancel: popup.closeAllPopups,
        })
      },
    }),
    config: {
      position: 'center',
      canClose: true,
      background: true,
      width: '26rem',
    },
  })
}

function resetSentence() {
  sentence.value = defaultSentence.value
}
</script>

<template>
  <TikoAppShell
    :app-name="shellAppName"
    :app-icon="runtimeAppConfig.appIcon"
    :app-icon-image-url="runtimeAppConfig.appIconImageUrl"
    :app-icon-media-category="runtimeAppConfig.appIconMediaCategory"
    :app-color="runtimeAppConfig.appColor"
    :theme-color="runtimeAppConfig.themeColor"
    avatar="ui/avatar"
    :actions="headerActions"
    :show-settings-button="parentMode"
    :labels="labels.shell"
    @header-action="headerAction"
    @avatar-click="runtime.handleAvatarClick"
  >
    <section :class="bemm('')" :data-color-mode="colorMode">
      <Popup />
      <section :class="bemm('sentence')" :aria-label="labels.sentenceLabel">
        <textarea
          id="yes-no-sentence"
          v-model="sentence"
          :class="bemm('sentence-input')"
          :rows="2"
          :maxlength="160"
          :aria-label="labels.sentenceLabel"
        />
        <div :class="bemm('sentence-actions')">
          <button
            :class="[bemm('round-control'), bemm('speak')]"
            type="button"
            :disabled="!canSpeakSentence || sentenceSpeechState !== 'idle'"
            :aria-busy="sentenceSpeechState === 'generating'"
            :data-state="sentenceSpeechState"
            :aria-label="labels.speak"
            @click="speakSentence"
          >
            <span v-if="sentenceSpeechState === 'generating'" :class="bemm('spinner')" aria-hidden="true"></span>
            <Icon v-else-if="sentenceSpeechState === 'playing'" name="media/playback-pause" size="large" aria-hidden="true" />
            <Icon v-else name="media/volume-iii" size="large" aria-hidden="true" />
          </button>
          <button
            v-if="sentence !== defaultSentence"
            :class="[bemm('round-control'), bemm('reset')]"
            type="button"
            :aria-label="labels.reset"
            @click="resetSentence"
          >
            <Icon name="wayfinding/cross" size="medium" aria-hidden="true" />
          </button>
        </div>
      </section>

      <p v-if="speakStatus === 'fallback'" :class="bemm('status')" role="status">{{ labels.fallback }}</p>
      <p v-if="speakStatus === 'error'" :class="bemm('status', { error: true })" role="alert">{{ labels.speechError }}</p>

      <TikoSettingsPanel
        v-if="settingsOpen"
        v-model:language="language"
        v-model:color-mode="colorMode"
        :languages="tikoLanguageOptions"
        :labels="labels.settingsPanel"
      >
        <TikoSegmentedControl
          v-model="labelSizeIndex"
          :label="labels.labelSize"
          :options="[labels.small, labels.medium, labels.large]"
        />
        <button
          type="button"
          :class="bemm('settings-action')"
          data-test="tiko-settings-answer-tiles"
          @click="openAnswerTilesSheet"
        >
          <span :class="bemm('settings-action-label')">{{ labels.answerTiles }}</span>
          <span :class="bemm('settings-action-value')">{{ selectedSetName }}</span>
          <Icon name="ui/edit-fat" size="small" aria-hidden="true" />
        </button>
      </TikoSettingsPanel>

      <aside v-if="historyOpen" :class="bemm('history')" :aria-label="labels.historyLabel">
        <strong :class="bemm('history-title')">{{ labels.historyTitle }}</strong>
        <p v-if="answerHistory.length === 0" :class="bemm('history-empty')">{{ labels.historyEmpty }}</p>
        <ol v-else :class="bemm('history-list')">
          <li
            v-for="(item, index) in answerHistoryLabels"
            :key="`${item}-${index}`"
            :class="bemm('history-item')"
          >{{ item }}</li>
        </ol>
      </aside>

      <div :class="bemm('answers')" role="list" :aria-label="labels.latest">
        <article
          v-for="(choice, index) in choices"
          :key="choice.id"
          role="listitem"
          :class="bemm('answer', ['', answeredId === choice.id ? 'answered' : ''])"
        >
          <TikoSquareTile
            data-test="tiko-answer-button"
            :title="choice.label"
            :background="colorTokenToHex(choice.color, choice.id === 'no' ? '#E03131' : '#2F9E44')"
            :image-src="answerImageSrc(choice)"
            :label-size="labelSize"
            @press="editMode ? openAnswerEditor(index) : answer(choice.id)"
          />
          <TikoEditBadge
            v-if="editMode"
            :edit-label="labels.edit"
            @press="openAnswerEditor(index)"
          />
        </article>
        <button
          v-if="editMode"
          type="button"
          :class="bemm('add-answer')"
          data-test="yes-no-add-answer"
          :aria-label="labels.addAnswer"
          @click="openAnswerEditor(null)"
        >
          <Icon name="ui/add-fat" size="large" aria-hidden="true" />
        </button>
      </div>
      <p v-if="latestAnswerLabel" :class="bemm('latest')">{{ labels.latest }}: {{ latestAnswerLabel }}</p>
    </section>
  </TikoAppShell>
</template>
