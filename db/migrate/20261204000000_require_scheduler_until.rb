class RequireSchedulerUntil < ActiveRecord::Migration[8.1]
  def up
    # Stop schedulers with no end time instead of enabling them indefinitely.
    change_column_null :scheduler, :until, false, Time.current
  end

  def down
    change_column_null :scheduler, :until, true
  end
end
