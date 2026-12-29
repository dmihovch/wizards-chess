package client

import "core:thread"
import "../shared/chess"
import "../shared/local_data"

Assessment_Job :: struct {
	worker: ^thread.Thread,
	profile_generation: u64,
	match_index: int,
	request: local_data.Assessment_Request,
	search: local_data.Assessment_Search,
	tactic: Maybe(local_data.Tactical_Receipt),
}

release_assessment_job :: proc(job: ^Assessment_Job) {
	if job.worker != nil do thread.destroy(job.worker)
	job^ = {}
}

update_assessment :: proc(app: ^App) {
	job := &app.assessment
	if job.worker != nil {
		if !thread.is_done(job.worker) do return
		thread.destroy(job.worker)
		if job.profile_generation == app.profile_generation {
			match := &app.profile.matches[job.match_index]
			result := match.settlement.?
			revised := result
			revised.assessment_pending = false
			revised.tactic = job.tactic
			match.settlement = revised
			if persist(app) {
				local_data.refresh_roster_tactics(&app.profile)
				app.next_assessment_match = job.match_index + 1
			} else {
				match.settlement = result
				app.assessment_paused = true
			}
		}
		job^ = {}
		return
	}
	if app.assessment_paused do return

	for app.next_assessment_match < len(app.profile.matches) {
		index := app.next_assessment_match
		match := &app.profile.matches[index]
		active := index == len(app.profile.matches) - 1
		result, settled := match.settlement.?
		if active && !settled && app.game.outcome == .Playing do return
		if !settled || !result.assessment_pending {
			app.next_assessment_match += 1
			continue
		}

		request: local_data.Assessment_Request
		if active {
			request = local_data.mate_assessment_request(&app.game)
		} else {
			game, restored := local_data.restore_match(match)
			if !restored {
				app.assessment_paused = true
				set_status(app, "Could not replay the game for assessment.")
				return
			}
			request = local_data.mate_assessment_request(&game)
			chess.destroy_game(&game)
		}
		job^ = {profile_generation = app.profile_generation, match_index = index,
			request = request, search = app.assessment_search}
		job.worker = thread.create_and_start_with_poly_data(job, run_assessment_job)
		if job.worker == nil {
			app.assessment_paused = true
			set_status(app, "Could not start the tactical assessment.")
		}
		return
	}
}

@(private)
run_assessment_job :: proc(job: ^Assessment_Job) {
	job.tactic = local_data.assess_mate_loss(job.request, job.search)
}
