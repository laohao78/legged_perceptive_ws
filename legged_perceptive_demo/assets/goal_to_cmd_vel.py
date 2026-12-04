#!/usr/bin/env python3
"""Reactive /move_base_simple/goal -> cmd_vel controller.

Rotate toward the goal, walk to it, then rotate in place to the requested yaw.
A green sphere (/goal_marker) marks the goal and is removed on arrival.

The OCS2 goal-pose reference has a local minimum for large yaw changes (a
-180 goal tends to stop around -90), while cmd_vel yaw tracking is stable, so
goals are executed through the cmd_vel interface (via cmd_vel_relay).
"""
import math

import rospy
import tf2_ros
import tf2_geometry_msgs  # noqa: F401  (registers PoseStamped transforms)
from geometry_msgs.msg import PoseStamped, Twist
from nav_msgs.msg import Odometry
from visualization_msgs.msg import Marker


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
        self.marker_pub = rospy.Publisher('/goal_marker', Marker, queue_size=1, latch=True)
        self.goal = None
        self.state = None

        self.min_linear = rospy.get_param('~min_linear_speed', 0.1)
        self.max_linear = rospy.get_param('~max_linear_speed', 0.3)
        self.max_angular = rospy.get_param('~max_angular_speed', 1.5)
        self.rotate_threshold = rospy.get_param('~rotate_in_place_angle', 0.8)

        rospy.Subscriber('/move_base_simple/goal', PoseStamped, self.goal_cb)
        rospy.Subscriber('/odom', Odometry, self.odom_cb)
        rospy.Timer(rospy.Duration(0.05), self.loop)

    def publish_marker(self, delete=False):
        if self.goal is None and not delete:
            return
        mk = Marker()
        mk.header.frame_id = 'odom'
        mk.header.stamp = rospy.Time.now()
        mk.ns = 'goal'
        mk.id = 0
        mk.type = Marker.SPHERE
        mk.action = Marker.DELETE if delete else Marker.ADD
        if not delete:
            mk.pose.position.x = self.goal[0]
            mk.pose.position.y = self.goal[1]
            mk.pose.position.z = 0.25
            mk.pose.orientation.w = 1.0
            mk.scale.x = mk.scale.y = mk.scale.z = 0.15
            mk.color.r, mk.color.g, mk.color.b, mk.color.a = 0.1, 0.8, 0.2, 0.85
        self.marker_pub.publish(mk)

    def goal_cb(self, msg):
        try:
            pose = self.buffer.transform(msg, 'odom', rospy.Duration(0.2))
        except Exception as ex:
            rospy.logwarn('goal_to_cmd_vel: transform failed: %s', ex)
            return
        p = pose.pose.position
        self.goal = (p.x, p.y, yaw_of(pose.pose.orientation))
        self.publish_marker()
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
            # Face the goal. Above the threshold rotate in place first; below
            # it turn while walking.
            heading_err = normalize(math.atan2(dy, dx) - yaw)
            cmd.angular.z = clamp(1.2 * heading_err, -self.max_angular, self.max_angular)
            if abs(heading_err) < self.rotate_threshold:
                cmd.linear.x = clamp(0.8 * dist, self.min_linear, self.max_linear)
        else:
            # At the goal: rotate in place to the requested yaw.
            yaw_err = normalize(gyaw - yaw)
            cmd.angular.z = clamp(1.0 * yaw_err, -self.max_angular, self.max_angular)
            if abs(yaw_err) < 0.05:
                self.goal = None
                self.publish_marker(delete=True)
                self.pub.publish(Twist())  # one stop message
                return

        self.pub.publish(cmd)


if __name__ == '__main__':
    rospy.init_node('goal_to_cmd_vel')
    GoalToCmdVel()
    rospy.spin()
