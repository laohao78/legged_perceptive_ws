#!/usr/bin/env python3
"""Execute /move_base_simple/goal through the cmd_vel interface.

The OCS2 goal-pose reference has a local minimum for large yaw changes (a
-180 goal tends to stop around -90). This node converts a goal into cmd_vel:
rotate toward the goal, walk, then rotate in place to the final yaw -- the
interface the MPC/WBC tracks reliably (and which rqt_robot_steering also uses).

It is meant to run alongside cmd_vel_relay: its non-zero commands go
/cmd_vel -> cmd_vel_relay -> legged_target_trajectories_publisher, overriding
the goal-pose trajectory.
"""
import math

import rospy
import tf2_ros
import tf2_geometry_msgs  # noqa: F401  (registers PoseStamped transforms)
from geometry_msgs.msg import PoseStamped, Twist
from nav_msgs.msg import Odometry


def normalize(a):
    return math.atan2(math.sin(a), math.cos(a))


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def yaw_of(q):
    return math.atan2(2.0 * (q.w * q.z + q.x * q.y), 1.0 - 2.0 * (q.y * q.y + q.z * q.z))


class GoalToCmdVel:
    def __init__(self):
        self.buffer = tf2_ros.Buffer()
        self.listener = tf2_ros.TransformListener(self.buffer)
        self.pub = rospy.Publisher('/cmd_vel', Twist, queue_size=10)
        self.goal = None
        self.state = None

        # Linear speed is proportional to distance (0.5 * dist), clamped to
        # [min_linear_speed, max_linear_speed]. It is NOT a fixed speed.
        self.min_linear = rospy.get_param('~min_linear_speed', 0.06)
        self.max_linear = rospy.get_param('~max_linear_speed', 0.2)
        self.max_angular = rospy.get_param('~max_angular_speed', 1.0)
        # Above this heading error, rotate in place first; below it, turn while
        # walking. Large yaw changes (e.g. 180 deg) are more stable when done
        # in place.
        self.rotate_threshold = rospy.get_param('~rotate_in_place_angle', 0.8)

        rospy.Subscriber('/move_base_simple/goal', PoseStamped, self.goal_cb)
        rospy.Subscriber('/odom', Odometry, self.odom_cb)
        rospy.Timer(rospy.Duration(0.05), self.loop)

    def goal_cb(self, msg):
        try:
            pose = self.buffer.transform(msg, 'odom', rospy.Duration(0.2))
        except Exception as ex:  # tf2_ros.LookupException etc.
            rospy.logwarn('goal_to_cmd_vel: transform failed: %s', ex)
            return
        p = pose.pose.position
        self.goal = (p.x, p.y, yaw_of(pose.pose.orientation))
        rospy.loginfo('goal_to_cmd_vel: goal (%.2f, %.2f, yaw %.2f)', p.x, p.y, self.goal[2])

    def odom_cb(self, msg):
        p = msg.pose.pose.position
        self.state = (p.x, p.y, yaw_of(msg.pose.pose.orientation))

    def loop(self, _event):
        if self.goal is None or self.state is None:
            return
        gx, gy, gyaw = self.goal
        x, y, yaw = self.state
        dx, dy = gx - x, gy - y
        dist = math.hypot(dx, dy)
        cmd = Twist()

        if dist > 0.15:
            # Approach the goal while facing it.
            heading_err = normalize(math.atan2(dy, dx) - yaw)
            cmd.angular.z = clamp(1.2 * heading_err, -self.max_angular, self.max_angular)
            if abs(heading_err) < self.rotate_threshold:
                cmd.linear.x = clamp(0.5 * dist, self.min_linear, self.max_linear)
            # else: rotate in place (large heading change)
        else:
            # At the goal: rotate in place to the requested yaw.
            yaw_err = normalize(gyaw - yaw)
            cmd.angular.z = clamp(1.0 * yaw_err, -self.max_angular, self.max_angular)
            if abs(yaw_err) < 0.05:
                self.goal = None
                self.pub.publish(Twist())  # one stop message
                return

        self.pub.publish(cmd)


if __name__ == '__main__':
    rospy.init_node('goal_to_cmd_vel')
    GoalToCmdVel()
    rospy.spin()
