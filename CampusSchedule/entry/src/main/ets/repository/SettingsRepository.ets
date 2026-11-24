import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { SemesterConfig, createDefaultSemester } from '../domain/SemesterConfig';
import { AppConstants } from '../common/AppConstants';
import { AppLogger } from '../common/AppLogger';

/**
 * 学期与偏好配置仓储（Preferences）。
 * 读取时全部做类型兜底，避免历史脏值导致崩溃。
 */
export class SettingsRepository {
  private pref: preferences.Preferences | undefined = undefined;

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.pref !== undefined) {
      return;
    }
    this.pref = await preferences.getPreferences(context, AppConstants.PREF_NAME);
  }

  private requirePref(): preferences.Preferences {
    const current: preferences.Preferences | undefined = this.pref;
    if (current === undefined) {
      throw new Error('配置存储尚未初始化');
    }
    return current;
  }

  async load(nowMs: number): Promise<SemesterConfig> {
    const pref: preferences.Preferences = this.requirePref();
    const fallback: SemesterConfig = createDefaultSemester(nowMs,
      AppConstants.DEFAULT_SEMESTER_NAME, AppConstants.DEFAULT_TOTAL_WEEKS,
      AppConstants.DEFAULT_REMIND_AHEAD);

    const nameValue: preferences.ValueType =
      await pref.get(AppConstants.KEY_SEMESTER_NAME, fallback.semesterName);
    const startValue: preferences.ValueType =
      await pref.get(AppConstants.KEY_START_DATE, fallback.startDateMs);
    const weeksValue: preferences.ValueType =
      await pref.get(AppConstants.KEY_TOTAL_WEEKS, fallback.totalWeeks);
    const remindValue: preferences.ValueType =
      await pref.get(AppConstants.KEY_REMIND_ENABLED, fallback.remindEnabled);
    const aheadValue: preferences.ValueType =
      await pref.get(AppConstants.KEY_REMIND_AHEAD, fallback.remindAheadMinutes);
    const weekendValue: preferences.ValueType =
      await pref.get(AppConstants.KEY_SHOW_WEEKEND, fallback.showWeekend);

    const config: SemesterConfig = {
      semesterName: typeof nameValue === 'string' ? nameValue : fallback.semesterName,
      startDateMs: typeof startValue === 'number' ? startValue : fallback.startDateMs,
      totalWeeks: typeof weeksValue === 'number' ? weeksValue : fallback.totalWeeks,
      remindEnabled: typeof remindValue === 'boolean' ? remindValue : fallback.remindEnabled,
      remindAheadMinutes: typeof aheadValue === 'number' ? aheadValue : fallback.remindAheadMinutes,
      showWeekend: typeof weekendValue === 'boolean' ? weekendValue : fallback.showWeekend
    };
    return config;
  }

  async save(config: SemesterConfig): Promise<void> {
    const pref: preferences.Preferences = this.requirePref();
    await pref.put(AppConstants.KEY_SEMESTER_NAME, config.semesterName);
    await pref.put(AppConstants.KEY_START_DATE, config.startDateMs);
    await pref.put(AppConstants.KEY_TOTAL_WEEKS, config.totalWeeks);
    await pref.put(AppConstants.KEY_REMIND_ENABLED, config.remindEnabled);
    await pref.put(AppConstants.KEY_REMIND_AHEAD, config.remindAheadMinutes);
    await pref.put(AppConstants.KEY_SHOW_WEEKEND, config.showWeekend);
    await pref.flush();
    AppLogger.info('学期配置已保存');
  }

  /** 是否已完成首次示例数据播种 */
  async isSeeded(): Promise<boolean> {
    const pref: preferences.Preferences = this.requirePref();
    const value: preferences.ValueType = await pref.get(AppConstants.KEY_SEEDED, false);
    return typeof value === 'boolean' ? value : false;
  }

  async markSeeded(): Promise<void> {
    const pref: preferences.Preferences = this.requirePref();
    await pref.put(AppConstants.KEY_SEEDED, true);
    await pref.flush();
  }

  /** 读取已发布提醒的 ID 映射（JSON 字符串，空串表示没有） */
  async loadReminderMap(): Promise<string> {
    const pref: preferences.Preferences = this.requirePref();
    const value: preferences.ValueType = await pref.get(AppConstants.KEY_REMINDER_MAP, '');
    return typeof value === 'string' ? value : '';
  }

  async saveReminderMap(mapJson: string): Promise<void> {
    const pref: preferences.Preferences = this.requirePref();
    await pref.put(AppConstants.KEY_REMINDER_MAP, mapJson);
    await pref.flush();
  }

  /**
   * 同步读取「记住账号密码」偏好。
   * 导入页需要在 Web 组件创建前就知道要不要清登录态，等不了异步读取。
   */
  loadRememberAccountSync(): boolean {
    try {
      const pref: preferences.Preferences = this.requirePref();
      const value: preferences.ValueType = pref.getSync(AppConstants.KEY_REMEMBER_ACCOUNT, false);
      return value === true;
    } catch (error) {
      return false;
    }
  }

  /** 保存「记住账号密码」偏好 */
  saveRememberAccount(remember: boolean): void {
    try {
      const pref: preferences.Preferences = this.requirePref();
      pref.putSync(AppConstants.KEY_REMEMBER_ACCOUNT, remember);
      pref.flush();
    } catch (error) {
      // 偏好写入失败不影响主流程，下次进入按不记住处理
    }
  }
}
