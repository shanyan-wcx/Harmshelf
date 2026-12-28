import { LogEntry, LogLevel, Logger } from '../utils/Logger';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { LengthMetrics, uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { gradientBlurTitleBarStyle } from '../utils/Component';
import { getBottomContentInset } from '../utils/Layout';

@Builder
export function logBuilder(name: string, param: Object) {
  Log()
}

@ComponentV2
export struct Log {
  @Consumer() logScroller: Scroller = new Scroller()
  @Consumer() statusBarHeight: number = 0
  @Consumer() isStartPlaying: boolean = false
  @Consumer() logs: LogEntry[] = []
  @Consumer() context: common.UIAbilityContext | undefined = undefined
  @Local selectedFilter: number = 1
  @Local showLoadingProgress: boolean = false
  @Local displayLogs: LogEntry[] = []
  private exportingLogs: boolean = false

  private filterOptions: SelectOption[] = [
    { value: 'DEBUG' },
    { value: 'INFO' },
    { value: 'WARN' },
    { value: 'ERROR' }
  ]

  get filteredLogs(): LogEntry[] {
    const result: LogEntry[] = []
    for (const e of this.logs) {
      if (e.level >= this.selectedFilter) {
        result.push(e)
      }
    }
    return result
  }

  getColor(level: LogLevel): ResourceColor {
    if (level === LogLevel.DEBUG) {
      return Color.Green
    } else if (level === LogLevel.INFO) {
      return $r('sys.color.font')
    } else if (level === LogLevel.WARN) {
      return Color.Orange
    }
    return Color.Red
  }

  @Monitor('logs')
  onLogsChange() {
    if (this.showLoadingProgress) {
      return
    }
    this.displayLogs = this.filteredLogs
    setTimeout(() => {
      this.logScroller.scrollEdge(Edge.Bottom)
    }, 25)
  }

  refreshDisplay() {
    this.showLoadingProgress = true
    this.displayLogs = []
    setTimeout(() => {
      this.displayLogs = this.filteredLogs
      this.showLoadingProgress = false
      setTimeout(() => {
        this.logScroller.scrollEdge(Edge.Bottom)
      }, 75)
    }, 50)
  }

  copyAllLogs() {
    const text = this.filteredLogs.map((log: LogEntry) => `${log.timestamp} ${log.message}`).join('\n')
    if (text.length === 0) {
      return
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
    try { pasteboard.getSystemPasteboard().setData(data) } catch (_) {}
    try { this.getUIContext().getPromptAction().showToast({ message: '日志已复制', duration: 500 }) } catch (_) {}
  }

  async shareLogs(): Promise<void> {
    const ctx = this.context
    if (ctx === undefined || this.exportingLogs) {
      return
    }
    const dir = ctx.cacheDir
    const now = new Date()
    const name = `${now.getFullYear()}${String(now.getMonth() + 1).padStart(2, '0')}${String(now.getDate()).padStart(2, '0')}_${String(now.getHours()).padStart(2, '0')}_${String(now.getMinutes()).padStart(2, '0')}_${String(now.getSeconds()).padStart(2, '0')}.log`
    const filePath = `${dir}/${name}`

    const content: string = this.filteredLogs.map((log: LogEntry) => `${log.timestamp} ${log.message}`).join('\n')
    this.exportingLogs = true
    try {
      let files: string[] = []
      try { files = await fileIo.listFile(dir) } catch (_) {}
      for (const f of files) {
        if (f.endsWith('.log') && f !== name) {
          try { await fileIo.unlink(`${dir}/${f}`) } catch (_) {}
        }
      }

      const file: fileIo.File = await fileIo.open(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
      try {
        await fileIo.write(file.fd, content)
      } finally {
        await fileIo.close(file)
      }
    } catch (_) {
      return
    } finally {
      this.exportingLogs = false
    }

    const uri = fileUri.getUriFromPath(filePath)
    let utdTypeId: string | undefined
    try {
      utdTypeId = utd.getUniformDataTypeByFilenameExtension('.log', utd.UniformDataType.PLAIN_TEXT)
    } catch (e) {
      let error: BusinessError = e as BusinessError
      Logger.error(`getUniformDataTypeByFilenameExtension failed: ${error.message}`)
    }
    if (utdTypeId === undefined) {
      utdTypeId = utd.UniformDataType.PLAIN_TEXT
    }
    const shareData = new systemShare.SharedData({ utd: utdTypeId, uri: uri })
    const controller = new systemShare.ShareController(shareData)
    try {
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      })
    } catch (_) {}
  }

  build() {
    HdsNavDestination() {
      Stack() {
        if (this.showLoadingProgress) {
          Column() {
            LoadingProgress()
              .width(45)
              .height(45)
              .color($r('sys.color.loading_progress_focused_color'))
          }
          .height('100%')
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.displayLogs.length > 0) {
          List({ scroller: this.logScroller }) {
            Repeat<LogEntry>(this.displayLogs)
              .each((repeatItem: RepeatItem<LogEntry>) => {
              ListItem() {
                Row() {
                  Text(repeatItem.item.timestamp)
                    .fontColor($r('sys.color.font_secondary'))
                    .fontSize(16)
                    .margin({ right: 15 })
                    .copyOption(CopyOptions.LocalDevice)
                    .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
                  Text(repeatItem.item.message)
                    .fontSize(16)
                    .fontColor(this.getColor(repeatItem.item.level))
                    .wordBreak(WordBreak.BREAK_ALL)
                    .layoutWeight(1)
                    .textAlign(TextAlign.JUSTIFY)
                    .copyOption(CopyOptions.LocalDevice)
                    .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
            }
              .width('100%')
              .padding({ left: 20, right: 20, top: 4, bottom: 4 })
              .margin({ top: repeatItem.index === 0 ? this.statusBarHeight + 56 : 0, bottom: repeatItem.index === this.displayLogs.length - 1 ? getBottomContentInset(deviceInfo.deviceType === '2in1' ? 71 : 79, this.isStartPlaying, 150, false) : 0 })
              })
              .virtualScroll({ totalCount: this.displayLogs.length })
              .key((item: LogEntry) => item.timestamp + ':' + item.message)
          }
          .cachedCount(2)
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.None)
        }

        if (!this.showLoadingProgress && this.displayLogs.length === 0) {
          Text('没有日志')
            .fontSize(24)
            .fontColor($r('sys.color.font'))
            .margin({ bottom: 56 })
        }

        Row() {
          Select(this.filterOptions)
            .selected(this.selectedFilter)
            .value(this.filterOptions[this.selectedFilter].value)
            .onSelect((index: number) => {
              this.selectedFilter = index
              this.refreshDisplay()
            })
            .width(120)
            .margin({ left: 20 })
            .systemMaterial(new uiMaterial.ImmersiveMaterial({
              style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
              applyShadow: true,
              interactive: true,
              lightEffect: { color: Color.White }
            }))
        }
        .position({ bottom: getBottomContentInset(deviceInfo.deviceType === '2in1' ? 20 : 28, this.isStartPlaying, 99, false) })
        .width('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Center)
        .padding({ right: 20 })
      }
      .width('100%')
      .height('100%')
      .onAppear(() => {
        this.refreshDisplay()
      })
      }
      .width('100%')
      .height('100%')
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
      .titleBar({
        avoidLayoutSafeArea: true,
        enableComponentSafeArea: false,
        padding: {
          start: LengthMetrics.vp(16),
          end: deviceInfo.deviceType === '2in1' ? LengthMetrics.vp(4) : LengthMetrics.vp(16)
        },
        content: {
          title: {
            mainTitle: '日志'
          },
          menu: {
            value: [{
              content: {
                icon: $r('sys.symbol.doc'),
                label: 'copy',
                action: () => {
                  this.copyAllLogs()
                }
              }
            }, {
              content: {
                icon: $r('sys.symbol.share'),
                label: 'share',
                action: () => {
                  this.shareLogs()
                }
              }
            }]
          }
        },
        style: gradientBlurTitleBarStyle()
      })
      .hideBackButton(false)
      .backgroundColor($r('sys.color.background_secondary'))
      .bindToScrollable([this.logScroller])
    }
  }
