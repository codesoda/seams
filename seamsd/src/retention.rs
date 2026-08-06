use chrono::{DateTime, Utc};

use crate::{
    config::RetentionConfig,
    model::{LifecycleStatus, Registry},
};

pub fn refresh(registry: &mut Registry, config: &RetentionConfig, now: DateTime<Utc>) -> bool {
    let mut changed = false;
    for project in registry.projects.values_mut() {
        let age = now
            .signed_duration_since(project.last_activity)
            .to_std()
            .unwrap_or_default();
        let pulse = age <= config.active_window();
        if project.pulse != pulse {
            project.pulse = pulse;
            changed = true;
        }

        let next = match project.status {
            LifecycleStatus::Done => {
                if age > config.evict_after() {
                    LifecycleStatus::Evicted
                } else {
                    LifecycleStatus::Done
                }
            }
            LifecycleStatus::Evicted => LifecycleStatus::Evicted,
            _ if age > config.evict_after() => LifecycleStatus::Evicted,
            _ if age > config.cold_after() => LifecycleStatus::Cold,
            _ if age > config.idle_after() => LifecycleStatus::Idle,
            _ => LifecycleStatus::Active,
        };
        if project.status != next {
            project.status = next;
            changed = true;
        }
    }
    changed
}

#[cfg(test)]
mod tests {
    use chrono::{Duration, TimeZone};

    use crate::model::PublishEvent;

    use super::*;

    fn registry() -> Registry {
        let mut registry = Registry::default();
        registry.apply(PublishEvent {
            project_root: "/repo".into(),
            main_root: Some("/repo".into()),
            project_name: None,
            plan_title: None,
            seams_version: None,
            ts: Some(Utc.timestamp_opt(0, 0).unwrap()),
            kind: "command".into(),
            command: Some("plan".into()),
            agent: None,
            seam: None,
            detail: serde_json::json!({}),
        });
        registry
    }

    #[test]
    fn moves_through_retention_states() {
        let config = RetentionConfig::default();
        let base = Utc.timestamp_opt(0, 0).unwrap();
        let mut value = registry();
        refresh(&mut value, &config, base + Duration::minutes(31));
        assert_eq!(value.projects["/repo"].status, LifecycleStatus::Active);
        assert!(!value.projects["/repo"].pulse);
        refresh(&mut value, &config, base + Duration::hours(5));
        assert_eq!(value.projects["/repo"].status, LifecycleStatus::Idle);
        refresh(&mut value, &config, base + Duration::days(3));
        assert_eq!(value.projects["/repo"].status, LifecycleStatus::Cold);
        refresh(&mut value, &config, base + Duration::days(15));
        assert_eq!(value.projects["/repo"].status, LifecycleStatus::Evicted);
    }

    #[test]
    fn done_skips_idle_and_cold() {
        let mut value = registry();
        value.projects.get_mut("/repo").unwrap().status = LifecycleStatus::Done;
        let config = RetentionConfig::default();
        refresh(
            &mut value,
            &config,
            Utc.timestamp_opt(0, 0).unwrap() + Duration::days(3),
        );
        assert_eq!(value.projects["/repo"].status, LifecycleStatus::Done);
    }
}
